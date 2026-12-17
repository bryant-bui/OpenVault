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

enum _SymbolPreset {
  full('!@#\$%&*?', 'Đầy đủ !@#\$%&*?', 'Full !@#\$%&*?'),
  urlSafe('-_.~', 'An toàn URL', 'URL-safe -_.~'),
  basic('!@#\$', 'Cơ bản !@#', 'Basic !@#\$');

  const _SymbolPreset(this.pool, this.labelVi, this.labelEn);
  final String pool;
  final String labelVi;
  final String labelEn;
  String label(bool isVi) => isVi ? labelVi : labelEn;
}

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
  _SymbolPreset _symbolPreset = _SymbolPreset.full;

  String _output = '';
  int _score = 100;

  @override
  void initState() {
    super.initState();
    _generate();
  }

  String _letterPool() {
    final buf = StringBuffer();
    if (_upper) {
      buf.write(_avoidAmbiguous
          ? 'ABCDEFGHJKLMNPQRSTUVWXYZ'
          : 'ABCDEFGHIJKLMNOPQRSTUVWXYZ');
    }
    if (_lower) {
      buf.write(_avoidAmbiguous
          ? 'abcdefghijkmnpqrstuvwxyz'
          : 'abcdefghijklmnopqrstuvwxyz');
    }
    return buf.toString();
  }

  String _allowedPool() {
    final buf = StringBuffer(_letterPool());
    if (_digits) {
      buf.write(_avoidAmbiguous ? '23456789' : '0123456789');
    }
    if (_symbols) {
      buf.write(_symbolPreset.pool);
    }
    return buf.toString();
  }

  void _toggleCharset(bool current, VoidCallback flip) {
    final activeCount =
        [_upper, _lower, _digits, _symbols].where((v) => v).length;
    if (current && activeCount <= 1) return;
    setState(flip);
    _generate();
  }

  void _generate() {
    final bridge = RustCryptoBridge.instance;
    late String generated;
    switch (_mode) {
      case _GeneratorMode.passphrase:
        generated = bridge.generateEffPassphrase(
          wordCount: _words,
          separator: _separator,
          capitalize: _capitalize,
          includeNumber: _includeNumber,
        );
      case _GeneratorMode.random:
        final raw = bridge.generateRandomPassword(
          length: _length,
          upper: _upper,
          lower: _lower,
          digits: _digits,
          symbols: _symbols,
          avoidAmbiguous: _avoidAmbiguous,
        );
        final chars = raw.split('');
        if (_symbols && _symbolPreset != _SymbolPreset.full) {
          final allowedSym = _symbolPreset.pool;
          for (int i = 0; i < chars.length; i++) {
            if (!RegExp(r'[A-Za-z0-9]').hasMatch(chars[i]) &&
                !allowedSym.contains(chars[i])) {
              chars[i] = allowedSym[_rng.nextInt(allowedSym.length)];
            }
          }
        }
        final letters = _letterPool();
        if (_startWithLetter &&
            letters.isNotEmpty &&
            chars.isNotEmpty &&
            !RegExp(r'[A-Za-z]').hasMatch(chars[0])) {
          chars[0] = letters[_rng.nextInt(letters.length)];
        }
        if (_noAdjacentDuplicates && chars.length > 1) {
          final pool = _allowedPool();
          for (int i = 1; i < chars.length; i++) {
            if (chars[i] == chars[i - 1] && pool.length > 1) {
              final nextChar = i + 1 < chars.length ? chars[i + 1] : null;
              final candidates = [
                for (int k = 0; k < pool.length; k++)
                  if (pool[k] != chars[i - 1] && pool[k] != nextChar) pool[k],
              ];
              if (candidates.isNotEmpty) {
                chars[i] = candidates[_rng.nextInt(candidates.length)];
              }
            }
          }
        }
        generated = chars.join();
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
    final strengthLevel = strength['strength']?.toString() ?? 'strong';
    final computedScore = switch (strengthLevel) {
      'strong' => 100,
      'good' => 78,
      'fair' => 56,
      _ => 25,
    };
    setState(() {
      _output = generated;
      _score = computedScore;
    });
  }

  int _estimatedBits() => switch (_mode) {
        _GeneratorMode.passphrase =>
          (_words * 12.92 + (_includeNumber ? 6.5 : 0)).round(),
        _GeneratorMode.random =>
          (_length * (log(_allowedPool().length.clamp(2, 128)) / ln2)).round(),
        _GeneratorMode.memorable =>
          (((_length / 2).round().clamp(3, 12)) * (log(12) / ln2) +
                  (log(90) / ln2))
              .round(),
        _GeneratorMode.pin => (_pinLength * (log(10) / ln2)).round(),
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
    final strengthMeta = _score >= 80
        ? (color: ov.success, label: isVi ? 'Xuất sắc' : 'Strong')
        : (_score >= 55
            ? (color: ov.warning, label: isVi ? 'Trung bình' : 'Fair')
            : (color: ov.error, label: isVi ? 'Yếu' : 'Weak'));
    final bits = _estimatedBits();
    final charCount =
        _mode == _GeneratorMode.memorable ? _output.length : _length;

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
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.headlineMedium
                                ?.copyWith(color: ov.onSurface),
                          ),
                          Text(
                            isVi
                                ? 'Bảng điều khiển nhanh'
                                : 'Quick dashboard',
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
                      showBorder: false,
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
                                            ? '$charCount ký tự'
                                            : '$charCount chars')),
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
                              Material(
                                color: ov.surfaceContainerLow,
                                shape: const CircleBorder(),
                                child: InkWell(
                                  customBorder: const CircleBorder(),
                                  onTap: () => _copyAndNotify(isVi, l10n),
                                  child: SizedBox(
                                    width: 36,
                                    height: 36,
                                    child: Icon(
                                      Symbols.content_copy,
                                      size: 18,
                                      color: ov.primary,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: OvSpacing.gutterMd),
                          Row(
                            children: [
                              for (var i = 0; i < 4; i++) ...[
                                if (i > 0)
                                  const SizedBox(width: OvSpacing.gutterXs + 2),
                                Expanded(
                                  child: Container(
                                    height: 6,
                                    decoration: BoxDecoration(
                                      color: _score > i * 25
                                          ? strengthMeta.color
                                          : ov.surfaceContainerHigh,
                                      borderRadius: BorderRadius.circular(
                                        OvRadius.full,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: OvSpacing.gutterMd),
                          OutlinedButton.icon(
                            onPressed: _generate,
                            style: OutlinedButton.styleFrom(
                              backgroundColor: ov.surfaceContainerLow,
                              foregroundColor: ov.primary,
                              side: BorderSide.none,
                              minimumSize: const Size.fromHeight(40),
                              shape: const StadiumBorder(),
                            ),
                            icon: const Icon(Symbols.autorenew),
                            label: Text(l10n.generatorRegenerate),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: OvSpacing.gutterMd),

                    // 4-Mode segmented strip (Stitch 053)
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: ov.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(OvRadius.full),
                      ),
                      child: Row(
                        children: [
                          for (final entry in [
                            (
                              _GeneratorMode.passphrase,
                              l10n.generatorPassphraseTab
                            ),
                            (_GeneratorMode.random, l10n.generatorPasswordTab),
                            (
                              _GeneratorMode.memorable,
                              isVi ? 'Dễ đọc' : 'Memorable'
                            ),
                            (_GeneratorMode.pin, isVi ? 'Mã PIN' : 'PIN'),
                          ])
                            Expanded(
                              child: Material(
                                color: _mode == entry.$1
                                    ? ov.primaryContainer
                                    : Colors.transparent,
                                borderRadius:
                                    BorderRadius.circular(OvRadius.full),
                                child: InkWell(
                                  borderRadius:
                                      BorderRadius.circular(OvRadius.full),
                                  onTap: () {
                                    setState(() => _mode = entry.$1);
                                    _generate();
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 6,
                                    ),
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        entry.$2,
                                        maxLines: 1,
                                        style: textTheme.labelSmall?.copyWith(
                                          color: _mode == entry.$1
                                              ? ov.onPrimary
                                              : ov.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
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
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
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
      showBorder: false,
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
          _OvSlider(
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
                _ModeChip(
                  selected: _separator == sep,
                  label: sep == ' ' ? (isVi ? 'Khoảng trắng' : 'Space') : sep,
                  onTap: () {
                    setState(() => _separator = sep);
                    _generate();
                  },
                ),
            ],
          ),
          itemHairlineDivider(ov),
          _OvSwitchRow(
            title: isVi ? 'Viết hoa chữ cái đầu' : 'Capitalize words',
            value: _capitalize,
            onChanged: (v) {
              setState(() => _capitalize = v);
              _generate();
            },
          ),
          _OvSwitchRow(
            title: isVi ? 'Chèn kèm chữ số' : 'Include number',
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
      showBorder: false,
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
          _OvSlider(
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
                _ModeChip(
                  selected: _pinLength == preset,
                  label: isVi ? 'PIN $preset số' : '$preset digits',
                  onTap: () {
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
          showBorder: false,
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
              _OvSlider(
                value: _length.toDouble(),
                min: 8,
                max: 48,
                divisions: 40,
                onChanged: (v) {
                  setState(() => _length = v.round());
                  _generate();
                },
              ),
              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('8'),
                  Text('16'),
                  Text('32'),
                  Text('48'),
                ],
              ),
              const SizedBox(height: OvSpacing.gutterSm),
              Wrap(
                spacing: OvSpacing.gutterSm,
                children: [
                  for (final preset in const [16, 20, 24, 32])
                    _ModeChip(
                      selected: _length == preset,
                      label: preset == 20
                          ? (isVi ? 'Chuẩn 20' : 'Standard 20')
                          : (preset == 32
                              ? (isVi ? 'Tối đa 32' : 'Max 32')
                              : '$preset'),
                      onTap: () {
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
                        onTap: () =>
                            _toggleCharset(_upper, () => _upper = !_upper),
                      ),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Expanded(
                      child: _CharToggleTile(
                        badge: 'ab',
                        title: isVi ? 'Chữ thường' : 'Lowercase',
                        subtitle: 'a–z',
                        active: _lower,
                        onTap: () =>
                            _toggleCharset(_lower, () => _lower = !_lower),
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
                        onTap: () =>
                            _toggleCharset(_digits, () => _digits = !_digits),
                      ),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Expanded(
                      child: _CharToggleTile(
                        badge: '#@',
                        title: isVi ? 'Ký tự' : 'Symbols',
                        subtitle: _symbolPreset.pool,
                        active: _symbols,
                        onTap: () =>
                            _toggleCharset(_symbols, () => _symbols = !_symbols),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          if (_symbols) ...[
            const SizedBox(height: OvSpacing.gutterMd),
            OvLiquidGlassSurface(
              style: OvGlassStyle.surface,
              showBorder: false,
              borderRadius: BorderRadius.circular(OvRadius.xl),
              tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.90),
              padding: const EdgeInsets.all(OvSpacing.gutterLg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isVi ? 'Nhóm ký tự đặc biệt' : 'Symbol character set',
                    style: textTheme.titleSmall,
                  ),
                  const SizedBox(height: OvSpacing.gutterSm),
                  Wrap(
                    spacing: OvSpacing.gutterSm,
                    runSpacing: OvSpacing.gutterSm,
                    children: [
                      for (final preset in _SymbolPreset.values)
                        _ModeChip(
                          label: preset.label(isVi),
                          selected: _symbolPreset == preset,
                          onTap: () {
                            setState(() => _symbolPreset = preset);
                            _generate();
                          },
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: OvSpacing.gutterMd),
          OvLiquidGlassSurface(
            style: OvGlassStyle.surface,
            showBorder: false,
            borderRadius: BorderRadius.circular(OvRadius.xl),
            tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.90),
            padding: const EdgeInsets.symmetric(horizontal: OvSpacing.gutterLg),
            child: Column(
              children: [
                _OvSwitchRow(
                  title: isVi
                      ? 'Tránh ký tự dễ nhầm'
                      : 'Avoid ambiguous characters',
                  subtitle:
                      isVi ? 'Loại bỏ 0, O, 1, l, I' : 'Exclude 0, O, 1, l, I',
                  value: _avoidAmbiguous,
                  onChanged: (v) {
                    setState(() => _avoidAmbiguous = v);
                    _generate();
                  },
                ),
                itemHairlineDivider(ov),
                _OvSwitchRow(
                  title: isVi ? 'Bắt đầu bằng chữ cái' : 'Start with letter',
                  subtitle: isVi
                      ? 'Tương thích hệ thống cũ'
                      : 'Legacy system compatibility',
                  value: _startWithLetter && (_upper || _lower),
                  onChanged: (_upper || _lower)
                      ? (v) {
                          setState(() => _startWithLetter = v);
                          _generate();
                        }
                      : null,
                ),
                itemHairlineDivider(ov),
                _OvSwitchRow(
                  title: isVi
                      ? 'Không lặp ký tự liền kề'
                      : 'No adjacent duplicates',
                  subtitle: isVi
                      ? 'Tránh aa, 11, ## liên tiếp'
                      : 'Avoid aa, 11, ## in a row',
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
    return Material(
      color: selected
          ? ov.primaryContainer
          : ov.surfaceContainerLow,
      borderRadius: BorderRadius.circular(OvRadius.full),
      child: InkWell(
        borderRadius: BorderRadius.circular(OvRadius.full),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: OvSpacing.gutterMd,
            vertical: 6,
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: selected ? ov.onPrimary : ov.onSurfaceVariant,
                ),
          ),
        ),
      ),
    );
  }
}

/// Stitch 053 slider: 8px royal track on surface-container-high.
class _OvSlider extends StatelessWidget {
  const _OvSlider({
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.onChanged,
  });

  final double value;
  final double min;
  final double max;
  final int divisions;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return SliderTheme(
      data: SliderThemeData(
        trackHeight: 8,
        activeTrackColor: ov.primaryContainer,
        inactiveTrackColor: ov.surfaceContainerHigh,
        thumbColor: ov.surfaceContainerLowest,
        overlayColor: Colors.transparent,
        activeTickMarkColor: Colors.transparent,
        inactiveTickMarkColor: Colors.transparent,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 11),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 18),
      ),
      child: Slider(
        value: value,
        min: min,
        max: max,
        divisions: divisions,
        onChanged: onChanged,
      ),
    );
  }
}

/// Stitch 053 gen-switch: 44x24 pill, 20px thumb.
class _OvMiniSwitch extends StatelessWidget {
  const _OvMiniSwitch({required this.value, this.small = false});

  final bool value;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final w = small ? 36.0 : 44.0;
    final h = small ? 20.0 : 24.0;
    final thumb = small ? 16.0 : 20.0;
    return AnimatedContainer(
      duration: OvMotion.stateChange,
      width: w,
      height: h,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: value ? ov.primaryContainer : ov.outlineVariant,
        borderRadius: BorderRadius.circular(OvRadius.full),
      ),
      child: AnimatedAlign(
        duration: OvMotion.stateChange,
        alignment: value ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          width: thumb,
          height: thumb,
          decoration: BoxDecoration(
            color: ov.onPrimary,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: ov.secondary.withValues(alpha: 0.18),
                blurRadius: 4,
                offset: const Offset(0, 1),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OvSwitchRow extends StatelessWidget {
  const _OvSwitchRow({
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    return Opacity(
      opacity: onChanged == null ? 0.45 : 1,
      child: InkWell(
        onTap: onChanged == null ? null : () => onChanged!(!value),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: OvSpacing.gutterMd),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleMedium
                          ?.copyWith(color: ov.onSurface),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall
                            ?.copyWith(color: ov.onSurfaceVariant),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: OvSpacing.gutterMd),
              _OvMiniSwitch(value: value),
            ],
          ),
        ),
      ),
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
      showBorder: false,
      borderRadius: BorderRadius.circular(OvRadius.lg),
      tintColor: active
          ? ov.secondaryContainer.withValues(alpha: 0.45)
          : ov.surfaceContainerLowest.withValues(alpha: 0.85),
      padding: const EdgeInsets.symmetric(
        horizontal: OvSpacing.gutterSm,
        vertical: OvSpacing.gutterSm,
      ),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: active
                  ? ov.primaryContainer.withValues(alpha: 0.10)
                  : ov.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(OvRadius.sm),
            ),
            child: Center(
              child: Text(
                badge,
                style: OpenVaultTheme.monoStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: active ? ov.primary : ov.onSurfaceVariant,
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
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelSmall
                      ?.copyWith(color: ov.onSurface),
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: OpenVaultTheme.monoStyle(
                    fontSize: 11,
                    color: ov.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: OvSpacing.gutterXs),
          _OvMiniSwitch(value: active, small: true),
        ],
      ),
    );
  }
}
