// Minimal ADB transport for a local MuMu instance when the Windows adb server
// cannot initialize. Use the Android SDK's adb for USB and authenticated ADB.
const { createConnection } = require('node:net');
const { createReadStream, statSync } = require('node:fs');
const { randomUUID } = require('node:crypto');

const headerBytes = 24;
const maxPayload = 1024 * 1024;
const streamId = 1;

class Transport {
  constructor(socket) {
    this.socket = socket;
    this.chunks = socket[Symbol.asyncIterator]();
    this.buffer = Buffer.alloc(0);
  }

  async readBytes(size) {
    while (this.buffer.length < size) {
      const { value, done } = await this.chunks.next();
      if (done) throw new Error('MuMu closed the ADB connection.');
      this.buffer = Buffer.concat([this.buffer, value]);
    }
    const bytes = this.buffer.subarray(0, size);
    this.buffer = this.buffer.subarray(size);
    return bytes;
  }

  write(command, first = 0, second = 0, bytes = Buffer.alloc(0)) {
    const header = Buffer.alloc(headerBytes);
    header.write(command, 0, 4, 'ascii');
    header.writeUInt32LE(first, 4);
    header.writeUInt32LE(second, 8);
    header.writeUInt32LE(bytes.length, 12);
    header.writeUInt32LE(bytes.reduce((total, byte) => total + byte, 0), 16);
    header.writeUInt32LE((header.readUInt32LE(0) ^ -1) >>> 0, 20);
    this.socket.write(Buffer.concat([header, bytes]));
  }

  async read() {
    const header = await this.readBytes(headerBytes);
    const length = header.readUInt32LE(12);
    if (length > maxPayload || (header.readUInt32LE(0) ^ header.readUInt32LE(20)) !== -1) {
      throw new Error('Invalid ADB header from MuMu.');
    }
    return {
      command: header.toString('ascii', 0, 4),
      first: header.readUInt32LE(4),
      second: header.readUInt32LE(8),
      bytes: await this.readBytes(length),
    };
  }

  async handshake() {
    this.write('CNXN', 0x01000000, maxPayload, Buffer.from('host::\0'));
    const reply = await this.read();
    if (reply.command !== 'CNXN' || reply.second < 1024) {
      throw new Error('MuMu requires authentication or did not accept direct ADB. Use standard adb.');
    }
    this.packetSize = Math.min(reply.second, maxPayload);
  }

  async open(service) {
    this.write('OPEN', streamId, 0, Buffer.from(`${service}\0`));
    const reply = await this.read();
    if (reply.command !== 'OKAY' || reply.second !== streamId) {
      throw new Error('MuMu refused the requested ADB service.');
    }
    this.remote = reply.first;
  }

  async *receive() {
    while (true) {
      const message = await this.read();
      if (message.command === 'CLSE') {
        this.write('CLSE', streamId, this.remote);
        return;
      }
      if (message.command !== 'WRTE' || message.first !== this.remote ||
          message.second !== streamId) throw new Error('Unexpected ADB stream response.');
      this.write('OKAY', streamId, this.remote);
      yield message.bytes;
    }
  }

  async send(bytes) {
    for (let offset = 0; offset < bytes.length; offset += this.packetSize) {
      this.write('WRTE', streamId, this.remote, bytes.subarray(offset, offset + this.packetSize));
      const reply = await this.read();
      if (reply.command !== 'OKAY' || reply.first !== this.remote || reply.second !== streamId) {
        throw new Error('MuMu did not acknowledge uploaded data.');
      }
    }
  }
}

function localPort(serial) {
  const match = /^(?:127\.0\.0\.1|localhost):(\d{1,5})$/.exec(serial ?? '');
  const port = Number(match?.[1]);
  if (!port || port > 65535) throw new Error('Specify the local MuMu device port (127.0.0.1:PORT).');
  return port;
}

async function useTransport(port, action) {
  const socket = createConnection({ host: '127.0.0.1', port });
  socket.setTimeout(45000, () => socket.destroy(new Error('Timed out waiting for MuMu ADB.')));
  const transport = new Transport(socket);
  try {
    await transport.handshake();
    return await action(transport);
  } finally {
    socket.destroy();
  }
}

async function shell(port, command) {
  return useTransport(port, async (transport) => {
    await transport.open(`shell,v2,raw:${command}`);
    let buffer = Buffer.alloc(0);
    let status;
    for await (const chunk of transport.receive()) {
      buffer = Buffer.concat([buffer, chunk]);
      while (buffer.length >= 5) {
        const size = buffer.readUInt32LE(1);
        if (buffer.length < size + 5) break;
        const data = buffer.subarray(5, size + 5);
        if (buffer[0] === 1) process.stdout.write(data);
        if (buffer[0] === 2) process.stderr.write(data);
        if (buffer[0] === 3) status = data[0];
        buffer = buffer.subarray(size + 5);
      }
    }
    if (status === undefined) throw new Error('MuMu shell returned no exit status.');
    return status;
  });
}

function syncMessage(type, data) {
  const header = Buffer.alloc(8);
  header.write(type, 0, 4, 'ascii');
  header.writeUInt32LE(Buffer.isBuffer(data) ? data.length : data, 4);
  return Buffer.isBuffer(data) ? Buffer.concat([header, data]) : header;
}

async function push(port, file, destination) {
  await useTransport(port, async (transport) => {
    await transport.open('sync:');
    await transport.send(syncMessage('SEND', Buffer.from(`${destination},33206`)));
    for await (const bytes of createReadStream(file)) {
      await transport.send(syncMessage('DATA', bytes));
    }
    await transport.send(syncMessage('DONE', Math.floor(Date.now() / 1000)));
    for await (const bytes of transport.receive()) {
      if (bytes.toString('ascii', 0, 4) !== 'OKAY') throw new Error('MuMu file upload failed.');
      return;
    }
    throw new Error('MuMu did not confirm file upload.');
  });
}

async function run(args) {
  if (args[0] === 'connect' && args.length === 2) {
    await useTransport(localPort(args[1]), () => console.log(`connected to ${args[1]}`));
    return 0;
  }
  if (args[0] !== '-s') throw new Error('Select the local MuMu device with -s.');
  const port = localPort(args[1]);
  const [command, ...parameters] = args.slice(2);
  if (command === 'get-state' && parameters.length === 0) {
    await useTransport(port, () => console.log('device'));
    return 0;
  }
  if (command === 'shell' && parameters.length === 1) return shell(port, parameters[0]);
  if (command === 'push' && parameters.length === 2) {
    const [file, destination] = parameters;
    if (!statSync(file).isFile()) throw new Error('Upload source must be a regular file.');
    if (!destination.startsWith('/') || /[,\0]/.test(destination)) {
      throw new Error('Upload destination must be an absolute Android path without commas.');
    }
    await push(port, file, destination);
    return 0;
  }
  if (command === 'install' && parameters.length === 2 && parameters[0] === '-r') {
    const apk = parameters[1];
    if (!statSync(apk).isFile()) throw new Error('APK path must reference a regular file.');
    const destination = `/data/local/tmp/mining-verify-${randomUUID()}.apk`;
    try {
      await push(port, apk, destination);
      return await shell(port, `pm install -r ${destination}`);
    } finally {
      await shell(port, `rm -f ${destination}`);
    }
  }
  throw new Error('Expected connect, get-state, shell, push, or install -r.');
}

run(process.argv.slice(2)).then((status) => {
  process.exitCode = status;
}).catch((error) => {
  console.error(error.message);
  process.exitCode = 1;
});
