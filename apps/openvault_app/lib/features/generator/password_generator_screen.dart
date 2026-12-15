import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/crypto/rust_crypto_bridge.dart';
import '../../core/data/vault_repository.dart';
import '../../core/theme/ov_theme.dart';
import '../../core/widgets/dot_wave_background.dart';
import '../../core/widgets/matte_content_card.dart';
import '../../core/widgets/syntax_password_text.dart';
import '../../l10n/app_localizations.dart';

class PasswordGeneratorScreen extends ConsumerStatefulWidget {
  const PasswordGeneratorScreen({super.key});

  @override
  ConsumerState<PasswordGeneratorScreen> createState() =>
      _PasswordGeneratorScreenState();
}

class _PasswordGeneratorScreenState
    extends ConsumerState<PasswordGeneratorScreen> {
  bool _passphraseMode = true;
  int _words = 5;
  bool _capitalize = true;
  bool _includeNumber = true;

  int _length = 18;
  bool _upper = true;
  bool _lower = true;
  bool _digits = true;
  bool _symbols = true;

  String _output = '';
  int _score = 100;

  @override
  void initState() {
    super.initState();
    _generate();
  }

  void _generate() {
    final bridge = RustCryptoBridge.instance;
    final generated = _passphraseMode
        ? bridge.generateEffPassphrase(
            wordCount: _words,
            capitalize: _capitalize,
            includeNumber: _includeNumber,
          )
        : bridge.generateRandomPassword(
            length: _length,
            upper: _upper,
            lower: _lower,
            digits: _digits,
            symbols: _symbols,
          );
    final strength = bridge.call('classify_password_strength', {
      'password': generated,
    });
    setState(() {
      _output = generated;
      _score = (strength['score'] as num?)?.toInt() ?? 85;
    });
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final l10n = AppLocalizations.of(context);
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';

    return Scaffold(
      backgroundColor: ov.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(l10n.quickGenerator),
      ),
      body: DotWaveBackground(
        mode: ref.watch(dynamicBackgroundProvider),
        enabled: ref.watch(dynamicBgEnabledProvider),
        child: ListView(
          padding: const EdgeInsets.all(OvSpacing.pageMargin),
          children: [
            SegmentedButton<bool>(
              segments: [
                ButtonSegment(
                  value: true,
                  icon: const Icon(Symbols.abc),
                  label: Text(l10n.generatorPassphraseTab),
                ),
                ButtonSegment(
                  value: false,
                  icon: const Icon(Symbols.password),
                  label: Text(l10n.generatorPasswordTab),
                ),
              ],
              selected: {_passphraseMode},
              onSelectionChanged: (sel) {
                setState(() => _passphraseMode = sel.first);
                _generate();
              },
            ),
            const SizedBox(height: OvSpacing.gutterLg),
            MatteContentCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SyntaxColoredPasswordText(
                    password: _output,
                    fontSize: 18,
                    maxLines: 3,
                  ),
                  const SizedBox(height: OvSpacing.gutterMd),
                  LinearProgressIndicator(
                    value: (_score / 100).clamp(0.0, 1.0),
                    borderRadius: BorderRadius.circular(OvRadius.full),
                    color: _score >= 80 ? ov.success : ov.warning,
                    backgroundColor: ov.surfaceContainerHigh,
                  ),
                  const SizedBox(height: OvSpacing.gutterMd),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _generate,
                          icon: const Icon(Symbols.autorenew),
                          label: Text(l10n.generatorRegenerate),
                        ),
                      ),
                      const SizedBox(width: OvSpacing.gutterSm),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () {
                            ref
                                .read(clipboardCountdownProvider.notifier)
                                .copySensitive(
                                  label: l10n.masterPassword,
                                  value: _output,
                                );
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(l10n.copied)),
                            );
                          },
                          icon: const Icon(Symbols.content_copy),
                          label: Text(l10n.copyCode),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: OvSpacing.gutterMd),
            MatteContentCard(
              child: _passphraseMode
                  ? Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(l10n.generatorWordsCount),
                            Text('$_words'),
                          ],
                        ),
                        Slider(
                          value: _words.toDouble(),
                          min: 3,
                          max: 8,
                          divisions: 5,
                          onChanged: (v) {
                            setState(() => _words = v.round());
                            _generate();
                          },
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(isVi ? 'Viết hoa chữ cái đầu' : 'Capitalize words'),
                          value: _capitalize,
                          onChanged: (v) {
                            setState(() => _capitalize = v);
                            _generate();
                          },
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(isVi ? 'Chèn kèm chữ số' : 'Include number'),
                          value: _includeNumber,
                          onChanged: (v) {
                            setState(() => _includeNumber = v);
                            _generate();
                          },
                        ),
                      ],
                    )
                  : Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(l10n.generatorLength),
                            Text('$_length'),
                          ],
                        ),
                        Slider(
                          value: _length.toDouble(),
                          min: 10,
                          max: 48,
                          divisions: 38,
                          onChanged: (v) {
                            setState(() => _length = v.round());
                            _generate();
                          },
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('A–Z'),
                          value: _upper,
                          onChanged: (v) {
                            setState(() => _upper = v);
                            _generate();
                          },
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('a–z'),
                          value: _lower,
                          onChanged: (v) {
                            setState(() => _lower = v);
                            _generate();
                          },
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('0–9'),
                          value: _digits,
                          onChanged: (v) {
                            setState(() => _digits = v);
                            _generate();
                          },
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('!@#\$%^&*'),
                          value: _symbols,
                          onChanged: (v) {
                            setState(() => _symbols = v);
                            _generate();
                          },
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
