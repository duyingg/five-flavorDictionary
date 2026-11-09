// Flutter supplies these from pubspec.yaml or explicit build overrides.
// Do not keep an independent version fallback that can disagree with the APK.
const _buildName = String.fromEnvironment('FLUTTER_BUILD_NAME');
const _buildNumber = String.fromEnvironment('FLUTTER_BUILD_NUMBER');
const appVersion = _buildName == ''
    ? '开发构建'
    : _buildNumber == ''
        ? _buildName
        : '$_buildName+$_buildNumber';
