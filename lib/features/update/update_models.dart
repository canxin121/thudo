import 'dart:math' as math;

enum UpdateTargetPlatform { android, ios, macos, windows, linux, unknown }

enum UpdateInstallMode { autoRelaunch, androidApkInstaller, openReleasePage }

class SemanticVersion implements Comparable<SemanticVersion> {
  final int major;
  final int minor;
  final int patch;
  final String? preRelease;
  final String raw;

  const SemanticVersion({
    required this.major,
    required this.minor,
    required this.patch,
    this.preRelease,
    required this.raw,
  });

  static final RegExp _digitsOnly = RegExp(r'^\d+$');

  static SemanticVersion? tryParse(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) {
      return null;
    }

    var normalized = trimmed;
    if (normalized.startsWith('v') || normalized.startsWith('V')) {
      normalized = normalized.substring(1);
    }

    final buildIndex = normalized.indexOf('+');
    if (buildIndex != -1) {
      normalized = normalized.substring(0, buildIndex);
    }

    String corePart = normalized;
    String? preReleasePart;
    final dashIndex = normalized.indexOf('-');
    if (dashIndex != -1) {
      corePart = normalized.substring(0, dashIndex);
      preReleasePart = normalized.substring(dashIndex + 1);
      if (preReleasePart.isEmpty) {
        return null;
      }
      final preSegments = preReleasePart.split('.');
      if (preSegments.any((segment) => segment.isEmpty)) {
        return null;
      }
    }

    final parts = corePart.split('.');
    if (parts.length != 3) {
      return null;
    }
    if (!parts.every(_digitsOnly.hasMatch)) {
      return null;
    }

    final major = int.tryParse(parts[0]);
    final minor = int.tryParse(parts[1]);
    final patch = int.tryParse(parts[2]);
    if (major == null || minor == null || patch == null) {
      return null;
    }

    return SemanticVersion(
      major: major,
      minor: minor,
      patch: patch,
      preRelease: preReleasePart,
      raw: trimmed,
    );
  }

  @override
  int compareTo(SemanticVersion other) {
    final majorCmp = major.compareTo(other.major);
    if (majorCmp != 0) return majorCmp;

    final minorCmp = minor.compareTo(other.minor);
    if (minorCmp != 0) return minorCmp;

    final patchCmp = patch.compareTo(other.patch);
    if (patchCmp != 0) return patchCmp;

    final aPre = preRelease;
    final bPre = other.preRelease;
    if (aPre == null && bPre == null) return 0;
    if (aPre == null) return 1;
    if (bPre == null) return -1;

    final aParts = aPre.split('.');
    final bParts = bPre.split('.');
    final sharedLength = math.min(aParts.length, bParts.length);

    for (var i = 0; i < sharedLength; i++) {
      final aPart = aParts[i];
      final bPart = bParts[i];
      if (aPart == bPart) continue;

      final aIsNum = _digitsOnly.hasMatch(aPart);
      final bIsNum = _digitsOnly.hasMatch(bPart);

      if (aIsNum && bIsNum) {
        final cmp = int.parse(aPart).compareTo(int.parse(bPart));
        if (cmp != 0) return cmp;
      } else if (aIsNum) {
        return -1;
      } else if (bIsNum) {
        return 1;
      } else {
        final cmp = aPart.compareTo(bPart);
        if (cmp != 0) return cmp;
      }
    }

    return aParts.length.compareTo(bParts.length);
  }

  bool operator >(SemanticVersion other) => compareTo(other) > 0;

  bool operator >=(SemanticVersion other) => compareTo(other) >= 0;

  bool operator <(SemanticVersion other) => compareTo(other) < 0;

  bool operator <=(SemanticVersion other) => compareTo(other) <= 0;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SemanticVersion &&
        other.major == major &&
        other.minor == minor &&
        other.patch == patch &&
        other.preRelease == preRelease;
  }

  @override
  int get hashCode => Object.hash(major, minor, patch, preRelease);

  @override
  String toString() => preRelease == null
      ? '$major.$minor.$patch'
      : '$major.$minor.$patch-$preRelease';
}

class ReleaseAsset {
  final String name;
  final String downloadUrl;
  final int size;
  final String? sha256;

  const ReleaseAsset({
    required this.name,
    required this.downloadUrl,
    required this.size,
    this.sha256,
  });

  ReleaseAsset copyWith({String? sha256}) {
    return ReleaseAsset(
      name: name,
      downloadUrl: downloadUrl,
      size: size,
      sha256: sha256 ?? this.sha256,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ReleaseAsset &&
        other.name == name &&
        other.downloadUrl == downloadUrl &&
        other.size == size &&
        other.sha256 == sha256;
  }

  @override
  int get hashCode => Object.hash(name, downloadUrl, size, sha256);

  @override
  String toString() =>
      'ReleaseAsset(name: $name, size: $size, sha256: $sha256)';
}

class ReleaseInfo {
  final String tagName;
  final String version;
  final String name;
  final String body;
  final String htmlUrl;
  final bool prerelease;
  final DateTime? publishedAt;
  final List<ReleaseAsset> assets;

  const ReleaseInfo({
    required this.tagName,
    required this.version,
    required this.name,
    required this.body,
    required this.htmlUrl,
    required this.prerelease,
    this.publishedAt,
    required this.assets,
  });

  ReleaseInfo copyWith({List<ReleaseAsset>? assets}) {
    return ReleaseInfo(
      tagName: tagName,
      version: version,
      name: name,
      body: body,
      htmlUrl: htmlUrl,
      prerelease: prerelease,
      publishedAt: publishedAt,
      assets: assets ?? this.assets,
    );
  }
}

class UpdateCheckResult {
  final String currentVersion;
  final bool hasUpdate;
  final ReleaseInfo? release;
  final ReleaseAsset? matchedAsset;
  final UpdateInstallMode installMode;
  final String? fallbackReason;

  const UpdateCheckResult({
    required this.currentVersion,
    required this.hasUpdate,
    this.release,
    this.matchedAsset,
    required this.installMode,
    this.fallbackReason,
  });
}

final RegExp _sha256LinePattern = RegExp(r'^([0-9a-fA-F]{64})\s+\*?(.+)$');

Map<String, String> parseSha256Sums(String content) {
  final result = <String, String>{};
  for (final rawLine in content.split(RegExp(r'\r?\n'))) {
    final line = rawLine.trim();
    if (line.isEmpty || line.startsWith('#')) {
      continue;
    }
    final match = _sha256LinePattern.firstMatch(line);
    if (match == null) {
      continue;
    }
    final hex = match.group(1)!.toLowerCase();
    var filename = match.group(2)!.trim();
    if (filename.startsWith('./')) {
      filename = filename.substring(2);
    }
    if (filename.isNotEmpty) {
      result[filename] = hex;
    }
  }
  return result;
}

ReleaseAsset? selectBestAssetForPlatform({
  required List<ReleaseAsset> assets,
  required UpdateTargetPlatform platform,
  String? arch,
  String? linuxDistroHint,
  bool isAppImage = false,
}) {
  if (assets.isEmpty) {
    return null;
  }

  switch (platform) {
    case UpdateTargetPlatform.ios:
    case UpdateTargetPlatform.unknown:
      return null;
    case UpdateTargetPlatform.android:
      return _selectAndroidAsset(assets, arch);
    case UpdateTargetPlatform.macos:
      return _selectMacosAsset(assets, arch);
    case UpdateTargetPlatform.windows:
      return _selectWindowsAsset(assets, arch);
    case UpdateTargetPlatform.linux:
      return _selectLinuxAsset(
        assets,
        arch: arch,
        linuxDistroHint: linuxDistroHint,
        isAppImage: isAppImage,
      );
  }
}

ReleaseAsset? _firstMatch(
  List<ReleaseAsset> assets,
  bool Function(String lowerName) predicate,
) {
  for (final asset in assets) {
    if (predicate(asset.name.toLowerCase())) {
      return asset;
    }
  }
  return null;
}

String? _normalizeAndroidArch(String? arch) {
  final raw = arch?.trim().toLowerCase();
  if (raw == null || raw.isEmpty) return null;
  switch (raw) {
    case 'arm64':
    case 'aarch64':
    case 'arm64-v8a':
      return 'arm64-v8a';
    case 'arm':
    case 'armv7':
    case 'armeabi-v7a':
      return 'armeabi-v7a';
    case 'x64':
    case 'amd64':
    case 'x86_64':
      return 'x86_64';
    default:
      return raw;
  }
}

String? _normalizeDesktopArch(String? arch) {
  final raw = arch?.trim().toLowerCase();
  if (raw == null || raw.isEmpty) return null;
  switch (raw) {
    case 'x64':
    case 'x86_64':
    case 'amd64':
      return 'x64';
    case 'arm64':
    case 'aarch64':
      return 'arm64';
    default:
      return raw;
  }
}

ReleaseAsset? _selectAndroidAsset(List<ReleaseAsset> assets, String? arch) {
  final normArch = _normalizeAndroidArch(arch);
  if (normArch != null) {
    final exact = _firstMatch(
      assets,
      (name) => name.contains('android-$normArch') && name.endsWith('.apk'),
    );
    if (exact != null) return exact;
  }

  final universal = _firstMatch(
    assets,
    (name) => name.contains('android-universal') && name.endsWith('.apk'),
  );
  if (universal != null) return universal;

  return _firstMatch(assets, (name) => name.endsWith('.apk'));
}

ReleaseAsset? _selectMacosAsset(List<ReleaseAsset> assets, String? arch) {
  final universalDmg = _firstMatch(
    assets,
    (name) => name.contains('macos-universal') && name.endsWith('.dmg'),
  );
  if (universalDmg != null) return universalDmg;

  final normArch = _normalizeDesktopArch(arch);
  if (normArch != null) {
    final archDmg = _firstMatch(
      assets,
      (name) => name.contains('macos-$normArch') && name.endsWith('.dmg'),
    );
    if (archDmg != null) return archDmg;
  }

  final anyDmg = _firstMatch(assets, (name) => name.endsWith('.dmg'));
  if (anyDmg != null) return anyDmg;

  final macZip = _firstMatch(
    assets,
    (name) => name.contains('macos') && name.endsWith('.zip'),
  );
  if (macZip != null) return macZip;

  return _firstMatch(assets, (name) => name.endsWith('.zip'));
}

ReleaseAsset? _selectWindowsAsset(List<ReleaseAsset> assets, String? arch) {
  final normArch = _normalizeDesktopArch(arch) ?? 'x64';

  final archSetup = _firstMatch(
    assets,
    (name) =>
        name.contains('windows-$normArch-setup') && name.endsWith('.exe'),
  );
  if (archSetup != null) return archSetup;

  if (normArch != 'x64') {
    final x64Setup = _firstMatch(
      assets,
      (name) => name.contains('windows-x64-setup') && name.endsWith('.exe'),
    );
    if (x64Setup != null) return x64Setup;
  }

  final anySetupExe = _firstMatch(
    assets,
    (name) => name.contains('setup') && name.endsWith('.exe'),
  );
  if (anySetupExe != null) return anySetupExe;

  final archPortable = _firstMatch(
    assets,
    (name) =>
        name.contains('windows-$normArch-portable') && name.endsWith('.zip'),
  );
  if (archPortable != null) return archPortable;

  final x64Portable = _firstMatch(
    assets,
    (name) => name.contains('windows-x64-portable') && name.endsWith('.zip'),
  );
  if (x64Portable != null) return x64Portable;

  final anyExe = _firstMatch(assets, (name) => name.endsWith('.exe'));
  if (anyExe != null) return anyExe;

  return _firstMatch(
    assets,
    (name) => name.contains('windows') && name.endsWith('.zip'),
  );
}

ReleaseAsset? _matchLinuxByExtension(
  List<ReleaseAsset> assets,
  String extension,
  String? normArch,
) {
  final lowerExt = extension.toLowerCase();

  if (normArch != null) {
    final exact = _firstMatch(
      assets,
      (name) => name.contains('linux-$normArch') && name.endsWith(lowerExt),
    );
    if (exact != null) return exact;

    final aliases = normArch == 'x64'
        ? const ['amd64', 'x86_64']
        : normArch == 'arm64'
        ? const ['aarch64']
        : const <String>[];
    for (final alias in aliases) {
      final aliasMatch = _firstMatch(
        assets,
        (name) =>
            (name.contains('linux-$alias') || name.contains(alias)) &&
            name.endsWith(lowerExt),
      );
      if (aliasMatch != null) return aliasMatch;
    }
  }

  final linuxMatch = _firstMatch(
    assets,
    (name) => name.contains('linux') && name.endsWith(lowerExt),
  );
  if (linuxMatch != null) return linuxMatch;

  return _firstMatch(assets, (name) => name.endsWith(lowerExt));
}

ReleaseAsset? _selectLinuxAsset(
  List<ReleaseAsset> assets, {
  String? arch,
  String? linuxDistroHint,
  bool isAppImage = false,
}) {
  final normArch = _normalizeDesktopArch(arch);

  if (isAppImage) {
    final appImage = _matchLinuxByExtension(assets, '.appimage', normArch);
    if (appImage != null) return appImage;
    return _matchLinuxByExtension(assets, '.tar.gz', normArch);
  }

  final distro = linuxDistroHint?.trim().toLowerCase();
  if (distro != null && distro.isNotEmpty) {
    String? preferredExt;
    if (distro == 'deb' ||
        distro.contains('debian') ||
        distro.contains('ubuntu')) {
      preferredExt = '.deb';
    } else if (distro == 'rpm' ||
        distro.contains('fedora') ||
        distro.contains('rhel') ||
        distro.contains('centos') ||
        distro.contains('suse')) {
      preferredExt = '.rpm';
    } else if (distro == 'arch' || distro.contains('manjaro')) {
      preferredExt = '.pkg.tar.zst';
    }

    if (preferredExt != null) {
      final distroMatch = _matchLinuxByExtension(
        assets,
        preferredExt,
        normArch,
      );
      if (distroMatch != null) return distroMatch;
    }
  }

  final appImage = _matchLinuxByExtension(assets, '.appimage', normArch);
  if (appImage != null) return appImage;

  return _matchLinuxByExtension(assets, '.tar.gz', normArch);
}
