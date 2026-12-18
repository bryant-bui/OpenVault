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
import '../../core/widgets/ov_animations.dart';
import '../../core/widgets/syntax_password_text.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/l10n_ext.dart';
import '../items/item_shared_widgets.dart';

enum _GeneratorMode { passphrase, random, memorable, pin }

/// Single source of truth for the strength pill label, its color and the
/// 4-segment bar, so the three can never disagree.
///
/// The Rust core serializes its `PasswordStrength` enum as PascalCase
/// ("Weak" / "Fair" / "Good" / "Strong"). Matching those values against
/// lowercase literals made every generated password fall through to the
/// weak/red branch; [parse] therefore normalizes case first.
enum _StrengthLevel {
  weak(1),
  fair(2),
  good(3),
  strong(4);

  const _StrengthLevel(this.segments);

  /// Filled segments in the 4-segment bar.
  final int segments;

  static _StrengthLevel parse(
    Object? raw, {
    required String password,
    required num? entropyBits,
  }) {
    switch (raw?.toString().trim().toLowerCase()) {
      case 'weak':
        return _StrengthLevel.weak;
      case 'fair':
        return _StrengthLevel.fair;
      case 'good':
        return _StrengthLevel.good;
      case 'strong':
        return _StrengthLevel.strong;
    }
    // Unknown/missing level: derive it from the entropy the core reported
    // for this exact password, using the core's own thresholds, instead of
    // defaulting to weak (or strong).
    final bits = entropyBits?.toDouble() ?? 0;
    if (password.runes.length < 8 || bits < 40) return _StrengthLevel.weak;
    if (bits < 60) return _StrengthLevel.fair;
    if (bits < 80) return _StrengthLevel.good;
    return _StrengthLevel.strong;
  }
}

enum _SymbolPreset {
  full('!@#\$%&*?'),
  urlSafe('-_.~'),
  basic('!@#\$');

  const _SymbolPreset(this.pool);
  final String pool;
  String label(AppLocalizations l10n) => switch (this) {
    _SymbolPreset.full => l10n.generatorSymbolPresetFullLabel,
    _SymbolPreset.urlSafe => l10n.generatorSymbolPresetUrlSafe,
    _SymbolPreset.basic => l10n.generatorSymbolPresetBasicLabel,
  };
  String shortLabel(AppLocalizations l10n) => switch (this) {
    _SymbolPreset.full => l10n.generatorSymbolPresetFullShortLabel,
    _SymbolPreset.urlSafe => l10n.generatorSymbolPresetUrlSafe,
    _SymbolPreset.basic => l10n.generatorSymbolPresetBasicShortLabel,
  };
}

/// 053 | Tạo Mật Khẩu — Bảng Điều Khiển Nhanh (Light)
class PasswordGeneratorScreen extends ConsumerStatefulWidget {
  const PasswordGeneratorScreen({super.key});

  @override
  ConsumerState<PasswordGeneratorScreen> createState() =>
      _PasswordGeneratorScreenState();
}

class _PasswordGeneratorScreenState
    extends ConsumerState<PasswordGeneratorScreen> {
  final _rng = Random.secure();
  _GeneratorMode _mode = _GeneratorMode.random;

  // Passphrase options
  int _words = 4;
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
  bool _avoidAmbiguous = false;
  bool _startWithLetter = false;
  bool _noAdjacentDuplicates = true;
  _SymbolPreset _symbolPreset = _SymbolPreset.full;

  String _output = '';
  _StrengthLevel _strengthLevel = _StrengthLevel.weak;

  @override
  void initState() {
    super.initState();
    _generate();
  }

  String _letterPool() {
    final buf = StringBuffer();
    if (_upper) {
      buf.write(
        _avoidAmbiguous
            ? 'ABCDEFGHJKLMNPQRSTUVWXYZ'
            : 'ABCDEFGHIJKLMNOPQRSTUVWXYZ',
      );
    }
    if (_lower) {
      buf.write(
        _avoidAmbiguous
            ? 'abcdefghijkmnpqrstuvwxyz'
            : 'abcdefghijklmnopqrstuvwxyz',
      );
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
    final activeCount = [
      _upper,
      _lower,
      _digits,
      _symbols,
    ].where((v) => v).length;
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
          'ba',
          'ke',
          'lo',
          'mi',
          'na',
          'po',
          'ra',
          'su',
          'ti',
          'va',
          'xo',
          'ze',
        ];
        final count = (_length / 2).round().clamp(3, 12);
        final parts = List.generate(count, (i) {
          final s = syllables[_rng.nextInt(syllables.length)];
          return i == 0 ? s[0].toUpperCase() + s.substring(1) : s;
        });
        generated = '${parts.join()}${_rng.nextInt(90) + 10}!';
      case _GeneratorMode.pin:
        generated = List.generate(
          _pinLength,
          (_) => '${_rng.nextInt(10)}',
        ).join();
    }

    // Recomputed for the exact password just generated. Every option
    // change routes through _generate(), so the label, color and segments
    // (all derived from _strengthLevel in build) stay in sync.
    final strength = bridge.call('classify_password_strength', {
      'password': generated,
    });
    final level = _StrengthLevel.parse(
      strength['strength'],
      password: generated,
      entropyBits: strength['entropyBits'] as num?,
    );
    setState(() {
      _output = generated;
      _strengthLevel = level;
    });
  }

  int _estimatedBits() => switch (_mode) {
    _GeneratorMode.passphrase =>
      (_words * 12.92 + (_includeNumber ? 6.5 : 0)).round(),
    _GeneratorMode.random =>
      (_length * (log(_allowedPool().length.clamp(2, 128)) / ln2)).round(),
    _GeneratorMode.memorable =>
      (((_length / 2).round().clamp(3, 12)) * (log(12) / ln2) + (log(90) / ln2))
          .round(),
    _GeneratorMode.pin => (_pinLength * (log(10) / ln2)).round(),
  };

  void _copyAndNotify(AppLocalizations l10n) {
    ref
        .read(clipboardCountdownProvider.notifier)
        .copySensitive(label: l10n.generatorPassword, value: _output);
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
                style: Theme.of(context).textTheme.labelMedium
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
    final textTheme = Theme.of(context).textTheme;
    final strengthMeta = switch (_strengthLevel) {
      _StrengthLevel.weak => (
        color: ov.error,
        label: context.l10n.vaultPlusWeak,
      ),
      _StrengthLevel.fair => (
        color: ov.warning,
        label: context.l10n.vaultPlusFair,
      ),
      _StrengthLevel.good => (
        color: ov.success,
        label: context.l10n.vaultPlusGood,
      ),
      _StrengthLevel.strong => (
        color: ov.success,
        label: context.l10n.generatorStrong,
      ),
    };
    final bits = _estimatedBits();

    return Scaffold(
      backgroundColor: ov.background,
      body: DotWaveBackground(
        mode: ref.watch(dynamicBackgroundProvider),
        enabled: ref.watch(dynamicBgEnabledProvider),
        child: SafeArea(
          child: Column(
            children: [
              // Stitch 053 header: close · title/subtitle · refresh.
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  OvSpacing.pageMargin,
                  OvSpacing.gutterXl,
                  OvSpacing.pageMargin,
                  OvSpacing.gutterSm,
                ),
                child: Row(
                  children: [
                    ItemGlassCircleButton(
                      icon: Symbols.close,
                      onTap: () => context.canPop()
                          ? context.pop()
                          : context.go('/home'),
                    ),
                    const SizedBox(width: OvSpacing.gutterMd),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.l10n.generatorPasswordGenerator,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.headlineMedium?.copyWith(
                              color: ov.onSurface,
                            ),
                          ),
                          Text(
                            context.l10n.generatorQuickDashboard,
                            style: textTheme.bodySmall?.copyWith(
                              color: ov.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: OvSpacing.gutterMd),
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
                    OvEntrance(
                      index: 0,
                      child: _buildHeroCard(
                        ov,
                        l10n,
                        textTheme,
                        strengthMeta,
                        bits,
                      ),
                    ),
                    const SizedBox(height: OvSpacing.gutterMd),
                    OvEntrance(
                      index: 1,
                      child: _mode == _GeneratorMode.passphrase
                          ? _buildPassphraseControls(ov, l10n, textTheme)
                          : _mode == _GeneratorMode.pin
                          ? _buildPinControls(ov, textTheme)
                          : _buildRandomOrMemorableControls(
                              ov,
                              l10n,
                              textTheme,
                            ),
                    ),
                    const SizedBox(height: OvSpacing.gutterLg),
                    OvEntrance(
                      index: 2,
                      child: FilledButton.icon(
                        onPressed: () => _copyAndNotify(l10n),
                        style: FilledButton.styleFrom(
                          backgroundColor: ov.primaryContainer,
                          foregroundColor: ov.onPrimary,
                          overlayColor: ov.onPrimary.withValues(alpha: 0.08),
                          padding: const EdgeInsets.symmetric(
                            horizontal: OvSpacing.gutterLg,
                            vertical: OvSpacing.gutterMd,
                          ),
                          shape: const StadiumBorder(),
                        ),
                        icon: const Icon(Symbols.check_circle, size: 20),
                        label: Text(
                          context.l10n.generatorCopyUsePassword,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.labelLarge?.copyWith(
                            color: ov.onPrimary,
                          ),
                        ),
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

  /// Stitch 053 hero: strength pill + length badge, output box with inline
  /// copy, 4-segment strength bar, mode segmented strip inside the card.
  Widget _buildHeroCard(
    OpenVaultThemeTokens ov,
    AppLocalizations l10n,
    TextTheme textTheme,
    ({Color color, String label}) strengthMeta,
    int bits,
  ) {
    return OvLiquidGlassSurface(
      style: OvGlassStyle.surface,
      showBorder: false,
      borderRadius: BorderRadius.circular(OvRadius.xl),
      tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.85),
      padding: const EdgeInsets.all(OvSpacing.gutterLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: OvSpacing.gutterMd,
                  vertical: OvSpacing.gutterXs,
                ),
                decoration: BoxDecoration(
                  color: ov.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(OvRadius.full),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: strengthMeta.color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: OvSpacing.gutterXs),
                    Text(
                      '${strengthMeta.label} · $bits bits',
                      style: textTheme.labelSmall?.copyWith(
                        color: strengthMeta.color,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                _mode == _GeneratorMode.passphrase
                    ? (l10n.generatorWords(_words))
                    : (_mode == _GeneratorMode.pin
                          ? (l10n.generatorDigits(_pinLength))
                          : (l10n.generatorChars(_output.length))),
                style: OpenVaultTheme.monoStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: ov.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: OvSpacing.gutterMd),
          Container(
            padding: const EdgeInsets.all(OvSpacing.gutterMd),
            decoration: BoxDecoration(
              color: ov.surfaceContainerLow.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(OvRadius.lg),
            ),
            child: Row(
              children: [
                Expanded(
                  // One line, never wrapped or ellipsized: shrink the mono
                  // font to fit down to a readable 13px floor, then scroll
                  // horizontally instead of shrinking further. The copy
                  // button stays outside the scroll view.
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final length = _output.runes.length.clamp(1, 1 << 20);
                      // Red Hat Mono advance is ~0.6em per character.
                      final fitSize = constraints.maxWidth / (length * 0.62);
                      final fontSize = fitSize.clamp(13.0, 20.0);
                      return SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minWidth: constraints.maxWidth,
                          ),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: SyntaxColoredPasswordText(
                              password: _output,
                              fontSize: fontSize,
                              maxLines: 1,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(width: OvSpacing.gutterSm),
                _InlineCopyButton(onTap: () => _copyAndNotify(l10n)),
              ],
            ),
          ),
          const SizedBox(height: OvSpacing.gutterMd),
          Row(
            children: [
              for (var i = 0; i < 4; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: AnimatedContainer(
                    duration: OvMotion.stateChange,
                    height: 6,
                    decoration: BoxDecoration(
                      color: i < _strengthLevel.segments
                          ? strengthMeta.color
                          : ov.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(OvRadius.full),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: OvSpacing.gutterMd),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: ov.surfaceContainerLow,
              borderRadius: BorderRadius.circular(OvRadius.full),
            ),
            child: Row(
              children: [
                for (final entry in [
                  (_GeneratorMode.random, l10n.generatorRandomPassword, 5),
                  (_GeneratorMode.passphrase, l10n.generatorEFFPassphrase, 4),
                  (_GeneratorMode.memorable, l10n.generatorMemorable, 4),
                  (_GeneratorMode.pin, l10n.generatorPIN, 4),
                ])
                  Expanded(
                    flex: entry.$3,
                    child: AnimatedContainer(
                      duration: OvMotion.stateChange,
                      decoration: BoxDecoration(
                        color: _mode == entry.$1
                            ? ov.primaryContainer
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(OvRadius.full),
                        boxShadow: _mode == entry.$1
                            ? [
                                BoxShadow(
                                  color: ov.primaryContainer.withValues(
                                    alpha: 0.35,
                                  ),
                                  blurRadius: 12,
                                  offset: const Offset(0, 4),
                                ),
                              ]
                            : const [],
                      ),
                      child: Material(
                        color: Colors.transparent,
                        borderRadius: BorderRadius.circular(OvRadius.full),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(OvRadius.full),
                          hoverColor: ov.primaryContainer.withValues(
                            alpha: 0.08,
                          ),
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
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPassphraseControls(
    OpenVaultThemeTokens ov,
    AppLocalizations l10n,
    TextTheme textTheme,
  ) {
    return OvLiquidGlassSurface(
      style: OvGlassStyle.surface,
      showBorder: false,
      borderRadius: BorderRadius.circular(OvRadius.xl),
      tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.85),
      padding: const EdgeInsets.all(OvSpacing.gutterMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                l10n.generatorWORDS,
                style: _sectionLabelStyle(ov, textTheme),
              ),
              const SizedBox(width: OvSpacing.gutterSm),
              _ValuePill(l10n.generatorWords(_words)),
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
            runSpacing: OvSpacing.gutterSm,
            children: [
              for (final sep in const ['-', '_', '.', ' '])
                _ModeChip(
                  selected: _separator == sep,
                  label: sep == ' ' ? (l10n.generatorSpace) : sep,
                  onTap: () {
                    setState(() => _separator = sep);
                    _generate();
                  },
                ),
            ],
          ),
          const SizedBox(height: OvSpacing.gutterSm),
          itemHairlineDivider(ov),
          _OvSwitchRow(
            title: l10n.generatorCapitalizeWords,
            value: _capitalize,
            horizontalPadding: 0,
            onChanged: (v) {
              setState(() => _capitalize = v);
              _generate();
            },
          ),
          itemHairlineDivider(ov),
          _OvSwitchRow(
            title: l10n.generatorIncludeNumber,
            value: _includeNumber,
            horizontalPadding: 0,
            onChanged: (v) {
              setState(() => _includeNumber = v);
              _generate();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildPinControls(OpenVaultThemeTokens ov, TextTheme textTheme) {
    return OvLiquidGlassSurface(
      style: OvGlassStyle.surface,
      showBorder: false,
      borderRadius: BorderRadius.circular(OvRadius.xl),
      tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.85),
      padding: const EdgeInsets.all(OvSpacing.gutterMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                context.l10n.generatorLENGTH,
                style: _sectionLabelStyle(ov, textTheme),
              ),
              const SizedBox(width: OvSpacing.gutterSm),
              _ValuePill(context.l10n.generatorDigits(_pinLength)),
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
          const SizedBox(height: OvSpacing.gutterSm),
          itemHairlineDivider(ov),
          const SizedBox(height: OvSpacing.gutterSm),
          Text(
            context.l10n.generatorQUICKPRESETS,
            style: _sectionLabelStyle(ov, textTheme),
          ),
          const SizedBox(height: OvSpacing.gutterXs),
          Row(
            children: [
              for (final preset in const [4, 6, 8]) ...[
                if (preset != 4) const SizedBox(width: OvSpacing.gutterXs),
                Expanded(
                  child: _PresetChip(
                    label: 'PIN',
                    value: context.l10n.generatorDigits(preset),
                    selected: _pinLength == preset,
                    onTap: () {
                      setState(() => _pinLength = preset);
                      _generate();
                    },
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRandomOrMemorableControls(
    OpenVaultThemeTokens ov,
    AppLocalizations l10n,
    TextTheme textTheme,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Stitch 053: length + quick presets in one white card.
        OvLiquidGlassSurface(
          style: OvGlassStyle.surface,
          showBorder: false,
          borderRadius: BorderRadius.circular(OvRadius.xl),
          tintColor: ov.surfaceContainerLowest.withValues(alpha: 0.85),
          padding: const EdgeInsets.all(OvSpacing.gutterMd),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    l10n.generatorLENGTH,
                    style: _sectionLabelStyle(ov, textTheme),
                  ),
                  const SizedBox(width: OvSpacing.gutterSm),
                  _ValuePill(l10n.generatorChars(_length)),
                  const Spacer(),
                  _StepButton(
                    icon: Symbols.remove,
                    onTap: _length > 8
                        ? () {
                            setState(() => _length--);
                            _generate();
                          }
                        : null,
                  ),
                  const SizedBox(width: 6),
                  _StepButton(
                    icon: Symbols.add,
                    onTap: _length < 32
                        ? () {
                            setState(() => _length++);
                            _generate();
                          }
                        : null,
                  ),
                ],
              ),
              _OvSlider(
                value: _length.toDouble(),
                min: 8,
                max: 32,
                divisions: 24,
                onChanged: (v) {
                  setState(() => _length = v.round());
                  _generate();
                },
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (final mark in const ['8', '16', '24', '32'])
                    Text(
                      mark,
                      style: OpenVaultTheme.monoStyle(
                        fontSize: 12,
                        color: ov.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: OvSpacing.gutterSm),
              itemHairlineDivider(ov),
              const SizedBox(height: OvSpacing.gutterSm),
              Text(
                l10n.generatorQUICKPRESETS,
                style: _sectionLabelStyle(ov, textTheme),
              ),
              const SizedBox(height: OvSpacing.gutterXs),
              Row(
                children: [
                  Expanded(
                    child: _PresetChip(
                      label: l10n.generatorStandard,
                      value: '20',
                      selected: _length == 20,
                      onTap: () {
                        setState(() {
                          _mode = _GeneratorMode.random;
                          _length = 20;
                        });
                        _generate();
                      },
                    ),
                  ),
                  const SizedBox(width: OvSpacing.gutterXs),
                  Expanded(
                    child: _PresetChip(
                      label: l10n.generatorMax,
                      value: '32',
                      selected: _length == 32,
                      onTap: () {
                        setState(() {
                          _mode = _GeneratorMode.random;
                          _length = 32;
                        });
                        _generate();
                      },
                    ),
                  ),
                  const SizedBox(width: OvSpacing.gutterXs),
                  Expanded(
                    child: _PresetChip(
                      label: 'PIN',
                      value: l10n.generator6Digits,
                      selected: false,
                      onTap: () {
                        setState(() {
                          _mode = _GeneratorMode.pin;
                          _pinLength = 6;
                        });
                        _generate();
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        if (_mode == _GeneratorMode.random) ...[
          const SizedBox(height: OvSpacing.gutterMd),
          _SectionLabel(l10n.generatorCHARACTERSETS),
          const SizedBox(height: OvSpacing.gutterXs),
          Column(
            children: [
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _CharToggleTile(
                        badge: 'AB',
                        title: l10n.generatorUppercase,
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
                        title: l10n.generatorLowercase,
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
                        title: l10n.generatorDigits2,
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
                        title: l10n.generatorSymbols,
                        subtitle: '!@#\$',
                        active: _symbols,
                        accentTertiary: true,
                        onTap: () => _toggleCharset(
                          _symbols,
                          () => _symbols = !_symbols,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: OvSpacing.gutterLg),
          // Stitch 053: advanced rules have no outer card, hairlines only.
          _SectionLabel(l10n.generatorADVANCEDRULES),
          const SizedBox(height: OvSpacing.gutterXs),
          if (_symbols) ...[
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: OvSpacing.gutterXs,
                vertical: OvSpacing.gutterMd,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          l10n.generatorSymbolCharacterSet,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleMedium?.copyWith(
                            color: ov.onSurface,
                          ),
                        ),
                      ),
                      const SizedBox(width: OvSpacing.gutterSm),
                      Text(
                        _symbolPreset.shortLabel(l10n),
                        style: OpenVaultTheme.monoStyle(
                          fontSize: 12,
                          color: ov.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: OvSpacing.gutterSm),
                  Row(
                    children: [
                      for (final preset in _SymbolPreset.values) ...[
                        if (preset != _SymbolPreset.values.first)
                          const SizedBox(width: OvSpacing.gutterXs),
                        Expanded(
                          child: _ModeChip(
                            label: preset.label(l10n),
                            selected: _symbolPreset == preset,
                            onTap: () {
                              setState(() => _symbolPreset = preset);
                              _generate();
                            },
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            itemHairlineDivider(ov),
          ],
          _OvSwitchRow(
            title: l10n.generatorAvoidAmbiguousCharacters,
            subtitle: l10n.generatorExclude0O1LI,
            value: _avoidAmbiguous,
            onChanged: (v) {
              setState(() => _avoidAmbiguous = v);
              _generate();
            },
          ),
          itemHairlineDivider(ov),
          _OvSwitchRow(
            title: l10n.generatorStartWithLetter,
            subtitle: l10n.generatorLegacySystemCompatibility,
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
            title: l10n.generatorNoAdjacentDuplicates,
            subtitle: l10n.generatorAvoidAa11InARow,
            value: _noAdjacentDuplicates,
            onChanged: (v) {
              setState(() => _noAdjacentDuplicates = v);
              _generate();
            },
          ),
        ],
      ],
    );
  }
}

TextStyle? _sectionLabelStyle(OpenVaultThemeTokens ov, TextTheme textTheme) =>
    textTheme.labelSmall?.copyWith(
      color: ov.onSurfaceVariant,
      letterSpacing: 0.8,
    );

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: OvSpacing.gutterXs),
      child: Text(
        text,
        style: _sectionLabelStyle(ov, Theme.of(context).textTheme),
      ),
    );
  }
}

/// Stitch 053 value pill next to the length label.
class _ValuePill extends StatelessWidget {
  const _ValuePill(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: OvSpacing.gutterSm,
        vertical: 2,
      ),
      decoration: BoxDecoration(
        color: ov.primaryContainer.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(OvRadius.full),
      ),
      child: Text(
        text,
        style: OpenVaultTheme.monoStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: ov.primary,
        ),
      ),
    );
  }
}

/// Stitch 053 inline copy: white circle, royal icon; royal on hover.
class _InlineCopyButton extends StatefulWidget {
  const _InlineCopyButton({required this.onTap});

  final VoidCallback onTap;

  @override
  State<_InlineCopyButton> createState() => _InlineCopyButtonState();
}

class _InlineCopyButtonState extends State<_InlineCopyButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return OvPressable(
      pressedScale: 0.9,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Material(
          color: _hovered ? ov.primaryContainer : ov.surfaceContainerLowest,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            hoverColor: Colors.transparent,
            onTap: widget.onTap,
            child: SizedBox(
              width: 36,
              height: 36,
              child: Icon(
                Symbols.content_copy,
                size: 18,
                color: _hovered ? ov.onPrimary : ov.primary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Stitch 053 length stepper: 32px circle on surface-container-low.
class _StepButton extends StatelessWidget {
  const _StepButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return OvPressable(
      pressedScale: 0.88,
      child: Opacity(
        opacity: onTap == null ? 0.4 : 1,
        child: Material(
          color: ov.surfaceContainerLow,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            hoverColor: ov.primaryContainer.withValues(alpha: 0.08),
            onTap: onTap,
            child: SizedBox(
              width: 32,
              height: 32,
              child: Icon(icon, size: 18, color: ov.onSurface),
            ),
          ),
        ),
      ),
    );
  }
}

/// Stitch 053 quick-preset pill: label + mono value.
class _PresetChip extends StatelessWidget {
  const _PresetChip({
    required this.label,
    required this.value,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String value;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    return OvPressable(
      pressedScale: 0.95,
      child: AnimatedContainer(
        duration: OvMotion.stateChange,
        decoration: BoxDecoration(
          color: selected ? ov.primaryContainer : ov.surfaceContainerLow,
          borderRadius: BorderRadius.circular(OvRadius.full),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: ov.primaryContainer.withValues(alpha: 0.35),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ]
              : const [],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(OvRadius.full),
          child: InkWell(
            borderRadius: BorderRadius.circular(OvRadius.full),
            hoverColor: ov.primaryContainer.withValues(alpha: 0.08),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelSmall?.copyWith(
                        color: selected ? ov.onPrimary : ov.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    value,
                    maxLines: 1,
                    style: OpenVaultTheme.monoStyle(
                      fontSize: 12,
                      color: selected
                          ? ov.onPrimary.withValues(alpha: 0.9)
                          : ov.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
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
    return OvPressable(
      pressedScale: 0.95,
      child: Material(
        color: selected ? ov.primaryContainer : ov.surfaceContainerLow,
        borderRadius: BorderRadius.circular(OvRadius.full),
        child: InkWell(
          borderRadius: BorderRadius.circular(OvRadius.full),
          hoverColor: ov.primaryContainer.withValues(alpha: 0.08),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: OvSpacing.gutterSm,
              vertical: 6,
            ),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: selected ? ov.onPrimary : ov.onSurfaceVariant,
              ),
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
        overlayColor: ov.primaryContainer.withValues(alpha: 0.08),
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
    this.horizontalPadding = OvSpacing.gutterXs,
  });

  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final double horizontalPadding;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    return Opacity(
      opacity: onChanged == null ? 0.45 : 1,
      child: InkWell(
        borderRadius: BorderRadius.circular(OvRadius.lg),
        hoverColor: ov.primaryContainer.withValues(alpha: 0.05),
        onTap: onChanged == null ? null : () => onChanged!(!value),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: horizontalPadding,
            vertical: OvSpacing.gutterMd,
          ),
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
                      style: textTheme.titleMedium?.copyWith(
                        color: ov.onSurface,
                      ),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall?.copyWith(
                          color: ov.onSurfaceVariant,
                        ),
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

class _CharToggleTile extends StatefulWidget {
  const _CharToggleTile({
    required this.badge,
    required this.title,
    required this.subtitle,
    required this.active,
    required this.onTap,
    this.accentTertiary = false,
  });

  final String badge;
  final String title;
  final String subtitle;
  final bool active;
  final VoidCallback onTap;
  final bool accentTertiary;

  @override
  State<_CharToggleTile> createState() => _CharToggleTileState();
}

class _CharToggleTileState extends State<_CharToggleTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final badgeColor = widget.accentTertiary ? ov.tertiary : ov.primary;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedOpacity(
        duration: OvMotion.stateChange,
        opacity: widget.active ? 1 : 0.7,
        child: OvLiquidGlassSurface(
          style: OvGlassStyle.surface,
          showBorder: false,
          borderRadius: BorderRadius.circular(OvRadius.xl),
          tintColor: _hovered
              ? ov.surfaceContainerLow.withValues(alpha: 0.95)
              : ov.surfaceContainerLowest.withValues(alpha: 0.90),
          padding: const EdgeInsets.symmetric(
            horizontal: OvSpacing.gutterSm,
            vertical: OvSpacing.gutterSm,
          ),
          onTap: widget.onTap,
          child: Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(OvRadius.sm),
                ),
                child: Center(
                  child: Text(
                    widget.badge,
                    style: OpenVaultTheme.monoStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: badgeColor,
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
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelSmall?.copyWith(
                        color: ov.onSurface,
                      ),
                    ),
                    Text(
                      widget.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: OpenVaultTheme.monoStyle(
                        fontSize: 12,
                        color: ov.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: OvSpacing.gutterXs),
              _OvMiniSwitch(value: widget.active, small: true),
            ],
          ),
        ),
      ),
    );
  }
}
