import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/crypto/rust_crypto_bridge.dart';
import '../../core/data/vault_repository.dart';
import '../../core/theme/ov_theme.dart';
import '../../core/widgets/dot_wave_background.dart';
import '../../core/widgets/liquid_glass_surface.dart';
import '../../core/widgets/syntax_password_text.dart';
import '../../l10n/app_localizations.dart';
import '../items/item_shared_widgets.dart';

enum _GeneratorMode { passphrase, random, memorable, pin }

/// 054 | Tạo Mật Khẩu Opt A — Bảng Điều Khiển Bento (Light)
class PasswordGeneratorScreen extends ConsumerStatefulWidget {
  const PasswordGeneratorScreen({super.key});

  @override
  ConsumerState<PasswordGeneratorScreen> createState() =>
      _PasswordGeneratorScreenState();
}

class _PasswordGeneratorScreenState
    extends ConsumerState<PasswordGeneratorScreen> {
  final _rng = Random.secure();
  _GeneratorMode _mode = _GeneratorMode.passphrase;

  // Passphrase options
  int _words = 5;
  bool _capitalize = true;
  bool _includeNumber = true;
  String _separator = '-';

  // Random / Memorable / PIN options
  int _length = 20;
  int _pinLength = 6;
  bool _upper = true;
  bool _lower = true;
  bool _digits = true;
  bool _symbols = true;
  bool _avoidAmbiguous = true;
  bool _startWithLetter = false;
  bool _noAdjacentDuplicates = false;

  String _output = '';
  int _score = 100;

  @override
  void initState() {
    super.initState();
    _generate();
  }

  void _generate() {
    final bridge = RustCryptoBridge.instance;
    late String generated;
    switch (_mode) {
      case _GeneratorMode.passphrase:
        var raw = bridge.generateEffPassphrase(
          wordCount: _words,
          capitalize: _capitalize,
          includeNumber: _includeNumber,
        );
        if (_separator != '-') {
          raw = raw.replaceAll('-', _separator);
        }
        generated = raw;
      case _GeneratorMode.random:
        var raw = bridge.generateRandomPassword(
          length: _length,
          upper: _upper,
          lower: _lower,
          digits: _digits,
          symbols: _symbols,
        );
        if (_avoidAmbiguous) {
          raw = raw.replaceAll(RegExp(r'[0O1lI]'), 'k');
        }
        if (_startWithLetter && raw.isNotEmpty && !RegExp(r'[A-Za-z]').hasMatch(raw[0])) {
          raw = 'K${raw.substring(1)}';
        }
        if (_noAdjacentDuplicates && raw.length > 1) {
          final buf = StringBuffer(raw[0]);
          for (int i = 1; i < raw.length; i++) {
            final ch = raw[i];
            buf.write(ch == raw[i - 1] ? (ch == 'x' ? 'y' : 'x') : ch);
          }
          raw = buf.toString();
        }
        generated = raw;
      case _GeneratorMode.memorable:
        const syllables = [
          'ba', 'ke', 'lo', 'mi', 'na', 'po', 'ra', 'su', 'ti', 'va', 'xo', 'ze',
        ];
        final count = (_length / 2).round().clamp(3, 12);
        final parts = List.generate(count, (i) {
          final s = syllables[_rng.nextInt(syllables.length)];
          return i == 0 ? s[0].toUpperCase() + s.substring(1) : s;
        });
        generated = '${parts.join()}${_rng.nextInt(90) + 10}!';
      case _GeneratorMode.pin:
        generated = List.generate(_pinLength, (_) => '${_rng.nextInt(10)}').join();
    }

    final strength = bridge.call('classify_password_strength', {
      'password': generated,
    });
    setState(() {
      _output = generated;
      _score = (strength['score'] as num?)?.toInt() ?? 85;
    });
  }

  int _estimatedBits() => switch (_mode) {
        _GeneratorMode.passphrase => (_words * 12.9).round(),
        _GeneratorMode.random => (_length * 6.5).round(),
        _GeneratorMode.memorable => (_length * 4.2).round(),
        _GeneratorMode.pin => (_pinLength * 3.32).round(),
      };

  void _copyAndNotify(bool isVi, AppLocalizations l10n) {
    ref.read(clipboardCountdownProvider.notifier).copySensitive(
          label: isVi ? 'Mật khẩu' : 'Password',
          value: _output,
        );
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: context.ov.inverseSurface,
          content: Row(
            children: [
              Icon(Symbols.check_circle, size: 18, color: context.ov.success),
              const SizedBox(width: OvSpacing.gutterSm),
              Text(
                l10n.copied,
                style: Theme.of(context)
                    .textTheme
                    .labelMedium
                    ?.copyWith(color: context.ov.surfaceContainerLowest),
              ),
            ],
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final l10n = AppLocalizations.of(context);
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final textTheme = Theme.of(context).textTheme;
    final strengthMeta = itemPasswordStrengthMeta(_output, ov, isVi);
    final bits = _estimatedBits();

    return Scaffold(
      backgroundColor: ov.surface,
      body: DotWaveBackground(
        mode: ref.watch(dynamicBackgroundProvider),
        enabled: ref.watch(dynamicBgEnabledProvider),
        child: SafeArea(
          child: Column(
            children: [
              // Stitch Header
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  OvSpacing.pageMargin,
                  OvSpacing.gutterXl,
                  OvSpacing.pageMargin,
                  OvSpacing.gutterMd,
                ),
                child: Row(
                  children: [
                    ItemGlassCircleButton(
                      icon: Symbols.close,
                      onTap: () => context.canPop()
                          ? context.pop()
                          : context.go('/home'),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.quickGenerator,
                            style: textTheme.headlineMedium
                                ?.copyWith(color: ov.onSurface),
                          ),
                          Text(
                            isVi
                                ? 'Bảng điều khiển nhanh'
                                : 'Quick Bento dashboard',
                            style: textTheme.bodySmall
                                ?.copyWith(color: ov.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                    ItemGlassCircleButton(
                      icon: Symbols.refresh,
                      iconColor: ov.primary,
                      onTap: _generate,
                    ),
                  ],
                ),
              ),

              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    OvSpacing.pageMargin,
                    0,
                    OvSpacing.pageMargin,
                    OvSpacing.gutterXl,
                  ),
                  children: [
                    // Hero Output Bento Card
                    OvLiquidGlassSurface(
                      style: OvGlassStyle.surface,
                      borderRadius: BorderRadius.circular(OvRadius.xl),
                      tintColor:
                          ov.surfaceContainerLowest.withValues(alpha: 0.94),
                      padding: const EdgeInsets.all(OvSpacing.gutterLg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: OvSpacing.gutterSm,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: strengthMeta.color
                                      .withValues(alpha: 0.14),
                                  borderRadius:
                                      BorderRadius.circular(OvRadius.full),
                                ),
                                child: Text(
                                  '${strengthMeta.label} · $bits bits',
                                  style: textTheme.labelSmall
                                      ?.copyWith(color: strengthMeta.color),
                                ),
                              ),
                              Text(
                                _mode == _GeneratorMode.passphrase
                                    ? (isVi ? '$_words từ' : '$_words words')
                                    : (_mode == _GeneratorMode.pin
                                        ? (isVi
                                            ? '$_pinLength số'
                                            : '$_pinLength digits')
                                        : (isVi
                                            ? '$_length ký tự'
                                            : '$_length chars')),
                                style: textTheme.labelSmall
                                    ?.copyWith(color: ov.onSurfaceVariant),
                              ),
                            ],
                          ),
                          const SizedBox(height: OvSpacing.gutterMd),
                          Row(
                            children: [
                              Expanded(
                                child: SyntaxColoredPasswordText(
                                  password: _output,
                                  fontSize: 20,
                                  maxLines: 3,
                                ),
                              ),
                              IconButton(
                                onPressed: () => _copyAndNotify(isVi, l10n),
                                icon: Icon(
                                  Symbols.content_copy,
                                  color: ov.primary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: OvSpacing.gutterMd),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(OvRadius.full),
                            child: LinearProgressIndicator(
                              value: (_score / 100).clamp(0.0, 1.0),
                              minHeight: 6,
                              color: strengthMeta.color,
                              backgroundColor: ov.surfaceContainerHigh,
                            ),
                          ),
                          const SizedBox(height: OvSpacing.gutterMd),
                          OutlinedButton.icon(
                            onPressed: _generate,
                            style: OutlinedButton.styleFrom(
                              shape: const StadiumBorder(),
                            ),
                            icon: const Icon(Symbols.autorenew),
                            label: Text(l10n.generatorRegenerate),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: OvSpacing.gutterMd),

                    // 4-Mode Pill Strip
                    SizedBox(
                      height: 40,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          _ModeChip(
                            label: l10n.generatorPassphraseTab,
                            selected: _mode == _GeneratorMode.passphrase,
                            onTap: () {
                              setState(
                                () => _mode = _GeneratorMode.passphrase,
                              );
                              _generate();
                            },
                          ),
                          const SizedBox(width: OvSpacing.gutterSm),
                          _ModeChip(
                            label: l10n.generatorPasswordTab,
                            selected: _mode == _GeneratorMode.random,
                            onTap: () {
                              setState(() => _mode = _GeneratorMode.random);
                              _generate();
                            },
                          ),
                          const SizedBox(width: OvSpacing.gutterSm),
                          _ModeChip(
                            label: isVi ? 'Dễ đọc' : 'Memorable',
                            selected: _mode == _GeneratorMode.memorable,
                            onTap: () {
                              setState(() => _mode = _GeneratorMode.memorable);
                              _generate();
                            },
                          ),
                          const SizedBox(width: OvSpacing.gutterSm),
                          _ModeChip(
                            label: isVi ? 'Mã PIN' : 'PIN',
                            selected: _mode == _GeneratorMode.pin,
                            onTap: () {
                              setState(() => _mode = _GeneratorMode.pin);
                              _generate();
                            },
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: OvSpacing.gutterMd),

                    // Mode Controls Bento Card
                    if (_mode == _GeneratorMode.passphrase)
                      _buildPassphraseControls(ov, l10n, isVi, textTheme)
                    else if (_mode == _GeneratorMode.pin)
                      _buildPinControls(ov, isVi, textTheme)
                    else
                      _buildRandomOrMemorableControls(ov, l10n, isVi, textTheme),

                    const SizedBox(height: OvSpacing.gutterLg),

                    FilledButton.icon(
                      onPressed: () => _copyAndNotify(isVi, l10n),
                      style: FilledButton.styleFrom(
                        backgroundColor: ov.primaryContainer,
                        foregroundColor: ov.onPrimary,
                        minimumSize: const Size.fromHeight(52),
                        shape: const StadiumBorder(),
                      ),
                      icon: const Icon(Symbols.check_circle),
                      label: Text(
                        isVi
                            ? 'Sao chép & Dùng mật khẩu'
                            : 'Copy & Use Password',
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPassphraseControls(
    OpenVaultThemeTokens ov,
    AppLocalizations l10n,
    bool isVi,
    TextTheme textTheme,
  ) {
    return OvLiquidGlassSurface(
      style: OvGlassStyle.surface,
      borderRadius: BorderRadius.circular(OvRadius.xl),
      tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.90),
      padding: const EdgeInsets.all(OvSpacing.gutterLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(l10n.generatorWordsCount, style: textTheme.titleSmall),
              Text('$_words', style: textTheme.titleSmall),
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
          const SizedBox(height: OvSpacing.gutterXs),
          Wrap(
            spacing: OvSpacing.gutterSm,
            children: [
              for (final sep in const ['-', '_', '.', ' '])
                ChoiceChip(
                  selected: _separator == sep,
                  showCheckmark: false,
                  label: Text(sep == ' ' ? (isVi ? 'Khoảng trắng' : 'Space') : sep),
                  onSelected: (_) {
                    setState(() => _separator = sep);
                    _generate();
                  },
                ),
            ],
          ),
          itemHairlineDivider(ov),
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
      ),
    );
  }

  Widget _buildPinControls(
    OpenVaultThemeTokens ov,
    bool isVi,
    TextTheme textTheme,
  ) {
    return OvLiquidGlassSurface(
      style: OvGlassStyle.surface,
      borderRadius: BorderRadius.circular(OvRadius.xl),
      tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.90),
      padding: const EdgeInsets.all(OvSpacing.gutterLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                isVi ? 'Độ dài mã PIN' : 'PIN Length',
                style: textTheme.titleSmall,
              ),
              Text('$_pinLength', style: textTheme.titleSmall),
            ],
          ),
          Slider(
            value: _pinLength.toDouble(),
            min: 4,
            max: 12,
            divisions: 8,
            onChanged: (v) {
              setState(() => _pinLength = v.round());
              _generate();
            },
          ),
          Wrap(
            spacing: OvSpacing.gutterSm,
            children: [
              for (final preset in const [4, 6, 8])
                ChoiceChip(
                  selected: _pinLength == preset,
                  showCheckmark: false,
                  label: Text(isVi ? 'PIN $preset số' : '$preset digits'),
                  onSelected: (_) {
                    setState(() => _pinLength = preset);
                    _generate();
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRandomOrMemorableControls(
    OpenVaultThemeTokens ov,
    AppLocalizations l10n,
    bool isVi,
    TextTheme textTheme,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Length & Presets Bento Card
        OvLiquidGlassSurface(
          style: OvGlassStyle.surface,
          borderRadius: BorderRadius.circular(OvRadius.xl),
          tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.90),
          padding: const EdgeInsets.all(OvSpacing.gutterLg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.generatorLength,
                      style: textTheme.titleSmall,
                    ),
                  ),
                  IconButton(
                    onPressed: _length > 8
                        ? () {
                            setState(() => _length--);
                            _generate();
                          }
                        : null,
                    icon: const Icon(Symbols.remove),
                  ),
                  Text('$_length', style: textTheme.titleMedium),
                  IconButton(
                    onPressed: _length < 48
                        ? () {
                            setState(() => _length++);
                            _generate();
                          }
                        : null,
                    icon: const Icon(Symbols.add),
                  ),
                ],
              ),
              Slider(
                value: _length.toDouble(),
                min: 8,
                max: 48,
                divisions: 40,
                onChanged: (v) {
                  setState(() => _length = v.round());
                  _generate();
                },
              ),
              Wrap(
                spacing: OvSpacing.gutterSm,
                children: [
                  for (final preset in const [16, 20, 24, 32])
                    ChoiceChip(
                      selected: _length == preset,
                      showCheckmark: false,
                      label: Text(
                        preset == 20
                            ? (isVi ? 'Chuẩn 20' : 'Standard 20')
                            : (preset == 32
                                ? (isVi ? 'Tối đa 32' : 'Max 32')
                                : '$preset'),
                      ),
                      onSelected: (_) {
                        setState(() => _length = preset);
                        _generate();
                      },
                    ),
                ],
              ),
            ],
          ),
        ),

        if (_mode == _GeneratorMode.random) ...[
          const SizedBox(height: OvSpacing.gutterMd),
          // 2x2 Character Component Tiles (natural IntrinsicHeight)
          Column(
            children: [
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _CharToggleTile(
                        badge: 'AB',
                        title: isVi ? 'Chữ hoa' : 'Uppercase',
                        subtitle: 'A–Z',
                        active: _upper,
                        onTap: () {
                          setState(() => _upper = !_upper);
                          _generate();
                        },
                      ),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Expanded(
                      child: _CharToggleTile(
                        badge: 'ab',
                        title: isVi ? 'Chữ thường' : 'Lowercase',
                        subtitle: 'a–z',
                        active: _lower,
                        onTap: () {
                          setState(() => _lower = !_lower);
                          _generate();
                        },
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: OvSpacing.gutterSm),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _CharToggleTile(
                        badge: '09',
                        title: isVi ? 'Chữ số' : 'Digits',
                        subtitle: '0–9',
                        active: _digits,
                        onTap: () {
                          setState(() => _digits = !_digits);
                          _generate();
                        },
                      ),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Expanded(
                      child: _CharToggleTile(
                        badge: '#@',
                        title: isVi ? 'Ký tự' : 'Symbols',
                        subtitle: '!@#\$',
                        active: _symbols,
                        onTap: () {
                          setState(() => _symbols = !_symbols);
                          _generate();
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: OvSpacing.gutterMd),
          OvLiquidGlassSurface(
            style: OvGlassStyle.surface,
            borderRadius: BorderRadius.circular(OvRadius.xl),
            tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.90),
            padding: const EdgeInsets.symmetric(horizontal: OvSpacing.gutterLg),
            child: Column(
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    isVi ? 'Tránh ký tự dễ nhầm' : 'Avoid ambiguous characters',
                  ),
                  subtitle: Text(
                    isVi ? 'Loại bỏ 0, O, 1, l, I' : 'Exclude 0, O, 1, l, I',
                  ),
                  value: _avoidAmbiguous,
                  onChanged: (v) {
                    setState(() => _avoidAmbiguous = v);
                    _generate();
                  },
                ),
                itemHairlineDivider(ov),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    isVi ? 'Bắt đầu bằng chữ cái' : 'Start with letter',
                  ),
                  value: _startWithLetter,
                  onChanged: (v) {
                    setState(() => _startWithLetter = v);
                    _generate();
                  },
                ),
                itemHairlineDivider(ov),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    isVi
                        ? 'Không lặp ký tự liền kề'
                        : 'No adjacent duplicates',
                  ),
                  value: _noAdjacentDuplicates,
                  onChanged: (v) {
                    setState(() => _noAdjacentDuplicates = v);
                    _generate();
                  },
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _ModeChip extends StatelessWidget {
  const _ModeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return ChoiceChip(
      selected: selected,
      showCheckmark: false,
      label: Text(label),
      onSelected: (_) => onTap(),
      selectedColor: ov.primaryContainer,
      backgroundColor: ov.surfaceContainerLowest.withValues(alpha: 0.85),
      labelStyle: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: selected ? ov.onPrimary : ov.onSurfaceVariant,
          ),
      side: BorderSide.none,
      shape: const StadiumBorder(),
    );
  }
}

class _CharToggleTile extends StatelessWidget {
  const _CharToggleTile({
    required this.badge,
    required this.title,
    required this.subtitle,
    required this.active,
    required this.onTap,
  });

  final String badge;
  final String title;
  final String subtitle;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    return OvLiquidGlassSurface(
      style: OvGlassStyle.surface,
      borderRadius: BorderRadius.circular(OvRadius.lg),
      tintColor: active
          ? ov.secondaryContainer.withValues(alpha: 0.45)
          : ov.surfaceContainerLowest.withValues(alpha: 0.85),
      padding: const EdgeInsets.all(OvSpacing.gutterMd),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: active ? ov.primaryContainer : ov.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(OvRadius.sm),
            ),
            child: Center(
              child: Text(
                badge,
                style: OpenVaultTheme.monoStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: active ? ov.onPrimary : ov.onSurfaceVariant,
                ),
              ),
            ),
          ),
          const SizedBox(width: OvSpacing.gutterSm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(title, style: textTheme.labelMedium),
                Text(
                  subtitle,
                  style: OpenVaultTheme.monoStyle(
                    fontSize: 11,
                    color: ov.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
