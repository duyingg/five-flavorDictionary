import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wuwei_dictionary/app/culture_providers.dart';
import 'package:wuwei_dictionary/app/culture_reading_providers.dart';
import 'package:wuwei_dictionary/app/repository_providers.dart';
import 'package:wuwei_dictionary/app/user_state_providers.dart';
import 'package:wuwei_dictionary/features/data/han_script_converter.dart';
import 'package:wuwei_dictionary/features/domain/app_settings.dart';
import 'package:wuwei_dictionary/features/domain/appearance.dart';
import 'package:wuwei_dictionary/features/domain/culture_content.dart';
import 'package:wuwei_dictionary/features/domain/script.dart';

class _Settings extends SettingsController {
  @override
  Future<AppSettings> build() async => const AppSettings();
  void replace(AppSettings value) => state = AsyncData(value);
}

class _Converter implements HanScriptConverter {
  _Converter(this.revision);
  final int revision;
  @override
  String convert(String text, ScriptDisplay display) =>
      '${display.name}/$revision:$text';
  @override
  String toSimplified(String text) => convert(text, ScriptDisplay.simplified);
  @override
  String toTraditional(String text) => convert(text, ScriptDisplay.traditional);
}

CultureItem edition(String text, {List<CultureAnnotation>? annotations}) =>
    CultureItem(
        id: 'same-id',
        category: CultureCategory.classics,
        title: '测试',
        subtitle: '',
        summary: '',
        content: '',
        sourceId: 'test',
        passages: [
          CulturePassage(
              original: text, translation: '', annotations: annotations)
        ]);

void main() {
  test(
      'compiled edition follows text/script/converter, not presentation settings',
      () async {
    var revision = 1;
    final settings = _Settings();
    final container = ProviderContainer(overrides: [
      settingsControllerProvider.overrideWith(() => settings),
      hanScriptConverterProvider
          .overrideWith((ref) async => _Converter(revision)),
    ]);
    addTearDown(container.dispose);
    await container.read(settingsControllerProvider.future);
    await container.read(hanScriptConverterProvider.future);
    final item = edition('甲');
    final provider = passageDocumentProvider(item);
    final subscription = container.listen(provider, (_, __) {});
    addTearDown(subscription.close);
    final first = container.read(provider).requireValue;
    expect(first.blocks.single.text, 'simplified/1:甲');

    settings.replace(const AppSettings(fontScale: AppFontScale.large));
    container.read(cultureDisplayModeProvider.notifier).state = {
      CultureDisplayMode.translation
    };
    await container.pump();
    expect(container.read(provider).requireValue, same(first));
    settings
        .replace(const AppSettings(scriptDisplay: ScriptDisplay.traditional));
    await container.pump();
    final traditional = container.read(provider).requireValue;
    expect(traditional, isNot(same(first)));
    expect(traditional.blocks.single.text, 'traditional/1:甲');

    revision = 2;
    container.invalidate(hanScriptConverterProvider);
    await container.read(hanScriptConverterProvider.future);
    await container.pump();
    expect(container.read(provider).requireValue.blocks.single.text,
        'traditional/2:甲');
    final replacement = passageDocumentProvider(edition('乙'));
    expect(container.read(replacement).requireValue.blocks.single.text,
        'traditional/2:乙');
    expect(container.read(provider).requireValue.blocks.single.text,
        'traditional/2:甲');
  });

  test(
      'invalid bindings are represented as a document error, not a render exception',
      () async {
    final container = ProviderContainer(overrides: [
      settingsControllerProvider.overrideWith(_Settings.new),
      hanScriptConverterProvider
          .overrideWith((ref) async => const HanScriptConverter.empty()),
    ]);
    addTearDown(container.dispose);
    await container.read(settingsControllerProvider.future);
    await container.read(hanScriptConverterProvider.future);
    final invalid = edition('甲', annotations: [
      const CultureAnnotation(text: '超出正文', start: 0, end: 5),
    ]);
    expect(container.read(passageDocumentProvider(invalid)).hasError, isTrue);
    expect(
        container
            .read(passageDocumentProvider(edition('甲')))
            .requireValue
            .blocks
            .single
            .text,
        '甲');
  });

  test('last reader leaving disposes its pronunciation session', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final provider = passageReadingsProvider(edition('甲'));
    final subscription = container.listen(provider, (_, __) {});
    final session = container.read(provider);
    subscription.close();
    await container.pump();
    expect(() => session.reading(0), throwsStateError);
    final next = container.read(provider);
    expect(next, isNot(same(session)));
  });
}
