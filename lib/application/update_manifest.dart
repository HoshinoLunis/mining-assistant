import 'dart:convert';

final class UpdateVersion implements Comparable<UpdateVersion> {
  UpdateVersion(this.name, this.build) {
    if (!_pattern.hasMatch(name) || build < 1) {
      throw const FormatException('更新版本号或构建号无效。');
    }
    _parts = name.split('.').map(int.parse).toList(growable: false);
  }

  static final _pattern = RegExp(
    r'^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$',
  );
  final String name;
  final int build;
  late final List<int> _parts;

  @override
  int compareTo(UpdateVersion other) {
    for (var i = 0; i < _parts.length; i++) {
      final comparison = _parts[i].compareTo(other._parts[i]);
      if (comparison != 0) return comparison;
    }
    return build.compareTo(other.build);
  }

  @override
  String toString() => '$name+$build';
}

final class UpdateManifest {
  UpdateManifest._(this.version, this.publishedAt, this.notes, this.platforms);

  factory UpdateManifest.parse(String source) {
    final json = _object(jsonDecode(source), '清单');
    final platforms = _object(json['platforms'], 'platforms');
    final version = json['version'];
    final build = json['build'];
    final notes = json['notes'];
    final published = json['publishedAt'];
    if (version is! String || build is! int || notes is! String) {
      throw const FormatException('清单缺少有效的版本号、构建号或更新说明。');
    }
    final publishedAt = published is String
        ? DateTime.tryParse(published)
        : null;
    if (published != null && publishedAt == null) {
      throw const FormatException('清单发布时间无效。');
    }
    return UpdateManifest._(
      UpdateVersion(version, build),
      publishedAt,
      notes,
      Map.unmodifiable({
        for (final name in ['android', 'windows'])
          if (platforms.containsKey(name))
            name: UpdatePlatform._parse(_object(platforms[name], name)),
      }),
    );
  }

  final UpdateVersion version;
  final DateTime? publishedAt;
  final String notes;
  final Map<String, UpdatePlatform> platforms;
}

final class UpdatePlatform {
  UpdatePlatform._(this.universal, this.abiUrls);

  factory UpdatePlatform._parse(Map<String, dynamic> json) {
    final abis = _object(json['abiUrls'] ?? <String, dynamic>{}, 'abiUrls');
    return UpdatePlatform._(
      UpdatePackage._parse(json),
      Map.unmodifiable({
        for (final entry in abis.entries)
          entry.key: UpdatePackage._parse(_object(entry.value, entry.key)),
      }),
    );
  }

  final UpdatePackage universal;
  final Map<String, UpdatePackage> abiUrls;

  Iterable<UpdatePackage> packagesFor(List<String> supportedAbis) sync* {
    for (final abi in supportedAbis) {
      if (abiUrls[abi] case final package?) yield package;
    }
    yield universal;
  }
}

final class UpdatePackage {
  UpdatePackage._(this.sources, this.sha256, this.sizeBytes);

  factory UpdatePackage._parse(Map<String, dynamic> json) {
    final sha256 = json['sha256'];
    final size = json['sizeBytes'];
    final mirrors = json['mirrors'] ?? const [];
    if (sha256 is! String || !RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(sha256)) {
      throw const FormatException('安装包 SHA-256 无效。');
    }
    if (size != null && (size is! int || size <= 0)) {
      throw const FormatException('安装包大小无效。');
    }
    if (mirrors is! List) throw const FormatException('镜像列表无效。');
    return UpdatePackage._(
      List.unmodifiable([_url(json['url']), ...mirrors.map(_url)]),
      sha256.toLowerCase(),
      size as int?,
    );
  }

  final List<Uri> sources;
  final String sha256;
  final int? sizeBytes;
}

Map<String, dynamic> _object(Object? value, String field) {
  if (value is Map<String, dynamic>) return value;
  throw FormatException('清单字段 $field 无效。');
}

Uri _url(Object? value) {
  final uri = value is String ? Uri.tryParse(value) : null;
  if (uri == null ||
      (uri.scheme != 'https' && uri.scheme != 'http') ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty) {
    throw const FormatException('清单下载地址无效。');
  }
  return uri;
}
