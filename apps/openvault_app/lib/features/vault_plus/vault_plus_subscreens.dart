import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/crypto/rust_crypto_bridge.dart';
import '../../core/data/vault_repository.dart';
import '../../core/theme/ov_theme.dart';
import '../../core/widgets/dot_wave_background.dart';
import '../../l10n/l10n_ext.dart';
import '../items/item_shared_widgets.dart';
import 'vault_plus_sheets.dart';

/// 038 + 039 | Vault+ · Camera RAM Bảo Mật & Xem Trước Ảnh RAM (Light)
/// Route entry point: launches the real in-app RAM camera + preview +
/// encrypted import from vault_plus_sheets.dart, then returns. No stub:
/// every camera entry point (scan tile, add-document sheet, this route)
/// runs the same flow.
/// Flush royal heroes run under the status bar: white icons there,
/// dark icons again as soon as the route pops to a light tab.
const _heroStatusBarStyle = ovDarkSurfaceOverlayStyle;

class VaultPlusCameraScreen extends ConsumerStatefulWidget {
  const VaultPlusCameraScreen({super.key});

  @override
  ConsumerState<VaultPlusCameraScreen> createState() =>
      _VaultPlusCameraScreenState();
}

class _VaultPlusCameraScreenState extends ConsumerState<VaultPlusCameraScreen> {
  bool _launched = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _launch());
  }

  Future<void> _launch() async {
    if (_launched || !mounted) return;
    _launched = true;
    await captureVaultPlusRamPhotoAndImport(context, ref: ref);
    if (!mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/vault-plus');
    }
  }

  @override
  Widget build(BuildContext context) {
    return const _VaultPlusFlowLauncher(
      icon: Symbols.photo_camera,
      titleKey: 'camera',
    );
  }
}

/// 040 + 041 | Vault+ · Chọn Ảnh Thư Viện & Chọn Tệp PDF (Light)
/// Route entry point: launches the real system photo/PDF picker +
/// preview + encrypted import from vault_plus_sheets.dart, then returns.
class VaultPlusMediaPickerScreen extends ConsumerStatefulWidget {
  const VaultPlusMediaPickerScreen({super.key, required this.mode});

  final String mode;

  @override
  ConsumerState<VaultPlusMediaPickerScreen> createState() =>
      _VaultPlusMediaPickerScreenState();
}

class _VaultPlusMediaPickerScreenState
    extends ConsumerState<VaultPlusMediaPickerScreen> {
  bool _launched = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _launch());
  }

  Future<void> _launch() async {
    if (_launched || !mounted) return;
    _launched = true;
    if (widget.mode == 'pdf') {
      await pickVaultPlusPdfAndImport(context, ref: ref);
    } else {
      await pickVaultPlusPhotoAndImport(context, ref: ref);
    }
    if (!mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/vault-plus');
    }
  }

  @override
  Widget build(BuildContext context) {
    return _VaultPlusFlowLauncher(
      icon: widget.mode == 'pdf'
          ? Symbols.picture_as_pdf
          : Symbols.photo_library,
      titleKey: widget.mode == 'pdf' ? 'pdf' : 'gallery',
    );
  }
}

/// Flat launcher surface shown for the instant before the real camera /
/// system picker opens: #F4F5F7 background, white flat card, royal-blue
/// spinner. No border, gradient or shadow.
class _VaultPlusFlowLauncher extends StatelessWidget {
  const _VaultPlusFlowLauncher({required this.icon, required this.titleKey});

  final IconData icon;
  final String titleKey;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;
    final title = switch (titleKey) {
      'pdf' => l10n.vaultPlusRecentPDFs,
      'gallery' => l10n.vaultPlusChoosePhotos,
      _ => l10n.vaultPlusCaptureDocument,
    };
    return Scaffold(
      backgroundColor: ov.surface,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(OvSpacing.pageMargin),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  ItemGlassCircleButton(
                    icon: Symbols.close,
                    onTap: () => context.canPop()
                        ? context.pop()
                        : context.go('/vault-plus'),
                  ),
                  const SizedBox(width: OvSpacing.gutterSm),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.headlineMedium,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: OvSpacing.gutterLg),
              Container(
                padding: const EdgeInsets.all(OvSpacing.gutterXl),
                decoration: BoxDecoration(
                  color: ov.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(OvRadius.xl),
                ),
                child: Column(
                  children: [
                    Icon(icon, size: 40, color: ov.primaryContainer),
                    const SizedBox(height: OvSpacing.gutterMd),
                    CircularProgressIndicator(color: ov.primaryContainer),
                    const SizedBox(height: OvSpacing.gutterMd),
                    Text(
                      l10n.vaultPlusFilesAreEncryptedLocallyOnDevice,
                      textAlign: TextAlign.center,
                      style: textTheme.bodySmall?.copyWith(
                        color: ov.onSurfaceVariant,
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
}

/// 120 | Vault+ · Cài Đặt Vault+ (Light)
/// Header + royal storage hero + segmented auto-lock + 2x2 security
/// toggle grid + key/recovery rows + danger zone, per the updated
/// Stitch HTML Bùi supplied 2026-12-19. Real data only: usage from
/// server-measured documents over the 10 GB Vault+ quota, toggles bound to
/// the existing settings state.
class VaultPlusSettingsScreen extends ConsumerWidget {
  const VaultPlusSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;
    final safe = ref.watch(vaultPlusStateProvider);
    final notifier = ref.read(vaultPlusStateProvider.notifier);

    final serverUsage = ref.watch(serverStorageProvider).asData?.value;
    final localBytes = safe.documents.fold<int>(
      0,
      (acc, d) => acc + d.byteLength,
    );
    final totalBytes = serverUsage?.documentsR2Bytes ?? localBytes;
    const fallbackQuotaBytes = 10 * 1024 * 1024 * 1024;
    final quotaBytes = (serverUsage?.documentsQuotaBytes ?? 0) > 0
        ? serverUsage!.documentsQuotaBytes
        : fallbackQuotaBytes;
    final fraction = (totalBytes / quotaBytes).clamp(0.0, 1.0);
    final percent = totalBytes / quotaBytes * 100;
    final percentText = percent <= 0
        ? '0%'
        : percent < 0.1
        ? '< 0.1%'
        : '${percent.toStringAsFixed(percent < 10 ? 1 : 0)}%';
    String fmtBytes(int bytes) {
      if (bytes >= 1024 * 1024 * 1024) {
        return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
      }
      if (bytes >= 1024 * 1024) {
        return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
      }
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }

    final usedText = fmtBytes(totalBytes);
    final quotaText = fmtBytes(quotaBytes);

    return Scaffold(
      backgroundColor: ov.surface,
      body: DotWaveBackground(
        mode: ref.watch(dynamicBackgroundProvider),
        enabled: ref.watch(dynamicBgEnabledProvider),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  OvSpacing.pageMargin,
                  OvSpacing.gutterLg,
                  OvSpacing.pageMargin,
                  OvSpacing.gutterSm,
                ),
                child: Row(
                  children: [
                    ItemGlassCircleButton(
                      icon: Symbols.arrow_back,
                      onTap: () => context.canPop()
                          ? context.pop()
                          : context.go('/vault-plus'),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.vaultPlusVaultSettings,
                            style: textTheme.headlineMedium,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            l10n.vaultPlusSecurityLockSync,
                            style: textTheme.bodySmall?.copyWith(
                              color: ov.onSurfaceVariant,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: OvSpacing.gutterSm,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: ov.successSoft,
                        borderRadius: BorderRadius.circular(OvRadius.full),
                      ),
                      child: Text(
                        'Vault+',
                        style: OpenVaultTheme.monoStyle(
                          fontSize: 11,
                          color: ov.success,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    OvSpacing.pageMargin,
                    OvSpacing.gutterSm,
                    OvSpacing.pageMargin,
                    32,
                  ),
                  children: [
                    // Royal storage & protection hero.
                    Container(
                      padding: const EdgeInsets.all(OvSpacing.gutterLg),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            ov.primary,
                            ov.primaryContainer,
                            Color.lerp(
                              ov.primaryContainer,
                              Colors.white,
                              0.16,
                            )!,
                          ],
                          stops: const [0, 0.6, 1],
                        ),
                        borderRadius: BorderRadius.circular(OvRadius.lg),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(
                                    OvRadius.md,
                                  ),
                                ),
                                child: const Icon(
                                  Symbols.cloud_done,
                                  size: 20,
                                  color: Colors.white,
                                  fill: 1,
                                ),
                              ),
                              const SizedBox(width: OvSpacing.gutterSm),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      l10n.vaultPlusCloudStorage.toUpperCase(),
                                      style: textTheme.labelSmall?.copyWith(
                                        color: Colors.white.withValues(
                                          alpha: 0.8,
                                        ),
                                        letterSpacing: 0.8,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      '$usedText / $quotaText',
                                      style: textTheme.headlineMedium?.copyWith(
                                        color: Colors.white,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: OvSpacing.gutterSm),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(
                                    OvRadius.full,
                                  ),
                                ),
                                child: Text(
                                  percentText,
                                  style: OpenVaultTheme.monoStyle(
                                    fontSize: 12,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: OvSpacing.gutterSm),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(OvRadius.full),
                            child: LinearProgressIndicator(
                              value: fraction,
                              minHeight: 6,
                              backgroundColor: Colors.white.withValues(
                                alpha: 0.25,
                              ),
                              valueColor: const AlwaysStoppedAnimation(
                                Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(height: OvSpacing.gutterSm),
                          Align(
                            alignment: Alignment.centerRight,
                            child: Text(
                              'Vault+',
                              style: OpenVaultTheme.monoStyle(
                                fontSize: 12,
                                color: Colors.white.withValues(alpha: 0.85),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: OvSpacing.gutterMd),
                    // Segmented auto-lock selector.
                    _OvFlatCard(
                      color: ov.surfaceContainerLowest,
                      padding: const EdgeInsets.all(OvSpacing.gutterMd),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: ov.secondaryContainer.withValues(
                                    alpha: 0.75,
                                  ),
                                  borderRadius: BorderRadius.circular(
                                    OvRadius.sm,
                                  ),
                                ),
                                child: Icon(
                                  Symbols.timer,
                                  size: 20,
                                  color: ov.primary,
                                ),
                              ),
                              const SizedBox(width: OvSpacing.gutterSm),
                              Expanded(
                                child: Text(
                                  l10n.vaultPlusAutoLockAfter,
                                  style: textTheme.titleMedium,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Text(
                                l10n.vaultPlusMin(safe.autoLockMinutes),
                                style: OpenVaultTheme.monoStyle(
                                  fontSize: 12,
                                  color: ov.primary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: OvSpacing.gutterSm),
                          Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: ov.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(OvRadius.md),
                            ),
                            child: Row(
                              children: [
                                for (final mins in const [1, 3, 5, 10])
                                  Expanded(
                                    child: _OvSegmentButton(
                                      label: l10n.vaultPlusMin(mins),
                                      selected: safe.autoLockMinutes == mins,
                                      onTap: () => notifier.updateSettings(
                                        autoLockMinutes: mins,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: OvSpacing.gutterMd),
                    // Security toggles (lock-on-exit and screenshot
                    // protection live in main Settings, not duplicated here).
                    GridView.count(
                      crossAxisCount: 2,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: OvSpacing.gutterSm,
                      crossAxisSpacing: OvSpacing.gutterSm,
                      mainAxisExtent: 132,
                      children: [
                        _OvToggleCard(
                          icon: Symbols.gpp_maybe,
                          iconColor: const Color(0xFFB45309),
                          iconBackground: const Color(0xFFF59E0B)
                              .withValues(alpha: 0.15),
                          title: l10n.vaultPlusLockoutOnFailedAttempts,
                          subtitle: l10n.vaultPlus15MinuteCooldownAfter5Wrong,
                          value: safe.lockOnFailedAttempts,
                          onChanged: (v) =>
                              notifier.updateSettings(lockOnFailedAttempts: v),
                        ),
                        _OvToggleCard(
                          icon: Symbols.fingerprint,
                          iconColor: const Color(0xFF4F46E5),
                          iconBackground: const Color(0xFF6366F1)
                              .withValues(alpha: 0.15),
                          title: l10n.vaultPlusBiometricUnlock,
                          subtitle: l10n
                              .vaultPlusUseBiometricsInsteadOfTypingPassphrase,
                          value: safe.biometricFetchEnabled,
                          onChanged: (v) =>
                              notifier.updateSettings(biometricFetchEnabled: v),
                        ),
                      ],
                    ),
                    const SizedBox(height: OvSpacing.gutterMd),
                    // Key & recovery rows.
                    _OvFlatCard(
                      radius: OvRadius.md,
                      color: ov.surfaceContainerLowest,
                      child: Column(
                        children: [
                          _OvSettingsNavRow(
                            icon: Symbols.key,
                            iconColor: const Color(0xFFD97706),
                            iconBackground: const Color(0xFFF59E0B)
                                .withValues(alpha: 0.15),
                            title: l10n.vaultPlusChangeMasterPassphrase,
                            subtitle: l10n.vaultPlusReWrapSafeKeyWithANew,
                            onTap: () =>
                                context.push('/vault-plus/change-passphrase'),
                          ),
                          Divider(
                            height: 1,
                            thickness: 1,
                            color: ov.outlineVariant.withValues(alpha: 0.4),
                          ),
                          _OvSettingsNavRow(
                            icon: Symbols.vpn_key,
                            iconColor: const Color(0xFF047857),
                            iconBackground: const Color(0xFF10B981)
                                .withValues(alpha: 0.15),
                            title: l10n.vaultPlusEmergencyRecoveryKey,
                            subtitle:
                                l10n.vaultPlusViewOrRegenerate32CharBackup,
                            onTap: () =>
                                context.push('/vault-plus/recovery-key'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: OvSpacing.gutterMd),
                    // Explicit pinned-cache management. This is
                    // separate from Advanced cleanup, which keeps
                    // pinned offline documents.
                    _OvFlatCard(
                      radius: OvRadius.md,
                      color: ov.surfaceContainerLowest,
                      child: _OvSettingsNavRow(
                        icon: Symbols.cloud_done,
                        iconColor: ov.success,
                        iconBackground: ov.success.withValues(alpha: 0.15),
                        title: l10n.localeName.startsWith('vi')
                            ? 'Bản sao ngoại tuyến (đã mã hoá)'
                            : 'Offline copies (encrypted)',
                        subtitle: l10n.localeName.startsWith('vi')
                            ? 'Chạm để xoá cache và bỏ đánh dấu ngoại tuyến'
                            : 'Tap to clear cache and unmark offline docs',
                        onTap: () async {
                          final usage = await notifier.documentCacheUsage();
                          if (!context.mounted) return;
                          final vi = l10n.localeName.startsWith('vi');
                          final confirmed = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: Text(
                                vi
                                    ? 'Xoá bản sao ngoại tuyến?'
                                    : 'Clear offline copies?',
                              ),
                              content: Text(
                                vi
                                    ? 'Tổng cache ${formatVaultPlusCacheBytes(usage.totalBytes)}, trong đó ngoại tuyến cố định ${formatVaultPlusCacheBytes(usage.pinnedBytes)}. Xoá tại đây sẽ xoá cả cache tạm và bản ngoại tuyến, đồng thời bỏ mọi đánh dấu; tài liệu trên máy chủ không bị ảnh hưởng.'
                                    : 'Total cache ${formatVaultPlusCacheBytes(usage.totalBytes, vietnamese: false)}, including pinned offline ${formatVaultPlusCacheBytes(usage.pinnedBytes, vietnamese: false)}. Clearing here removes temporary and offline copies and unmarks all documents; server documents are unaffected.',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(ctx, false),
                                  child: Text(vi ? 'Huỷ' : 'Cancel'),
                                ),
                                TextButton(
                                  onPressed: () => Navigator.pop(ctx, true),
                                  child: Text(vi ? 'Xoá' : 'Clear'),
                                ),
                              ],
                            ),
                          );
                          if (confirmed == true) {
                            await notifier.clearOfflineCache();
                          }
                        },
                      ),
                    ),
                    const SizedBox(height: OvSpacing.gutterMd),
                    // Danger zone.
                    _OvFlatCard(
                      radius: OvRadius.md,
                      color: ov.errorContainer.withValues(alpha: 0.5),
                      onTap: () => context.push('/vault-plus/delete'),
                      padding: const EdgeInsets.all(OvSpacing.gutterMd),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: ov.errorContainer,
                              borderRadius: BorderRadius.circular(OvRadius.xl),
                            ),
                            child: Icon(
                              Symbols.warning,
                              size: 16,
                              color: ov.error,
                            ),
                          ),
                          const SizedBox(width: OvSpacing.gutterMd),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  l10n.vaultPlusPermanentlyDeleteVault,
                                  style: textTheme.titleMedium?.copyWith(
                                    color: ov.error,
                                  ),
                                ),
                                Text(
                                  l10n.vaultPlusEraseAllFilesFoldersKeys,
                                  style: textTheme.bodySmall?.copyWith(
                                    color: ov.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Symbols.chevron_right,
                            size: 16,
                            color: ov.error,
                          ),
                        ],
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
}

/// Segmented auto-lock option (Stitch settings HTML): royal-blue pill
/// when selected, plain label otherwise.
class _OvSegmentButton extends StatelessWidget {
  const _OvSegmentButton({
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
      color: selected ? ov.primaryContainer : Colors.transparent,
      borderRadius: BorderRadius.circular(OvRadius.sm),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(OvRadius.sm),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text(
            label,
            textAlign: TextAlign.center,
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

/// 2x2 security toggle card: tinted icon box + compact switch on top,
/// title + subtitle below.
class _OvToggleCard extends StatelessWidget {
  const _OvToggleCard({
    required this.icon,
    required this.iconColor,
    required this.iconBackground,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBackground;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    return _OvFlatCard(
      color: ov.surfaceContainerLowest,
      onTap: () => onChanged(!value),
      padding: const EdgeInsets.all(OvSpacing.gutterMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: iconBackground,
                  borderRadius: BorderRadius.circular(OvRadius.md),
                ),
                child: Icon(icon, size: 20, color: iconColor),
              ),
              _OvCompactToggle(value: value, onChanged: onChanged),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: textTheme.titleMedium,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                subtitle,
                style: textTheme.bodySmall?.copyWith(
                  color: ov.onSurfaceVariant,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Compact 40x20 switch from the Stitch settings HTML.
class _OvCompactToggle extends StatelessWidget {
  const _OvCompactToggle({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return GestureDetector(
      onTap: () => onChanged(!value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: 40,
        height: 20,
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: value
              ? ov.primaryContainer
              : ov.outlineVariant.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(OvRadius.full),
        ),
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 150),
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            width: 16,
            height: 16,
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
          ),
        ),
      ),
    );
  }
}

/// Key/recovery row with tinted icon box (Stitch settings HTML).
class _OvSettingsNavRow extends StatelessWidget {
  const _OvSettingsNavRow({
    required this.icon,
    required this.iconColor,
    required this.iconBackground,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBackground;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: OvSpacing.gutterLg,
          vertical: OvSpacing.gutterMd,
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: iconBackground,
                borderRadius: BorderRadius.circular(OvRadius.xl),
              ),
              child: Icon(icon, size: 16, color: iconColor),
            ),
            const SizedBox(width: OvSpacing.gutterMd),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: textTheme.titleMedium),
                  Text(
                    subtitle,
                    style: textTheme.bodySmall?.copyWith(
                      color: ov.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Symbols.chevron_right, size: 16, color: ov.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}

/// 127 | Vault+ · Đổi Mật Khẩu Chính (Light)
class VaultPlusChangePassphraseScreen extends ConsumerStatefulWidget {
  const VaultPlusChangePassphraseScreen({super.key});

  @override
  ConsumerState<VaultPlusChangePassphraseScreen> createState() =>
      _VaultPlusChangePassphraseScreenState();
}

class _VaultPlusChangePassphraseScreenState
    extends ConsumerState<VaultPlusChangePassphraseScreen> {
  final _currentCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _obscure = true;
  String? _localError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(vaultPlusStateProvider.notifier).clearError();
    });
  }

  @override
  void dispose() {
    _currentCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (ref.read(vaultPlusStateProvider).isBusy) return;
    if (_newCtrl.text != _confirmCtrl.text) {
      setState(() => _localError = context.l10n.vaultPlusPassphrasesDoNotMatch);
      return;
    }
    setState(() => _localError = null);
    final ok = await ref
        .read(vaultPlusStateProvider.notifier)
        .changePassphrase(_currentCtrl.text, _newCtrl.text);
    if (ok && mounted) {
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/vault-plus');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;
    final safe = ref.watch(vaultPlusStateProvider);
    final rawLevel = _newCtrl.text.isEmpty
        ? ''
        : (RustCryptoBridge.instance.call('classify_password_strength', {
                'password': _newCtrl.text,
              })['strength']?.toString() ??
              '');
    final error =
        _localError ??
        (safe.lastError == null
            ? null
            : localizeVaultPlusError(safe.lastError!, l10n));

    return Scaffold(
      backgroundColor: ov.surface,
      body: DotWaveBackground(
        mode: ref.watch(dynamicBackgroundProvider),
        enabled: ref.watch(dynamicBgEnabledProvider),
        child: SafeArea(
          top: false,
          bottom: false,
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () => FocusScope.of(context).unfocus(),
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.only(bottom: OvSpacing.dockClearance),
              children: [
                // Royal hero (status bar blends into it):
                // gradient, dot/grid pattern, back + status pill, title,
                // divider, standard pills in a dark strip.
                AnnotatedRegion<SystemUiOverlayStyle>(
                  value: _heroStatusBarStyle,
                  child: Container(
                    width: double.infinity,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          ov.primary,
                          ov.primaryContainer,
                          Color.lerp(ov.primaryContainer, Colors.white, 0.16)!,
                        ],
                      ),
                      borderRadius: BorderRadius.vertical(
                        bottom: Radius.circular(OvRadius.heroBottom),
                      ),
                    ),
                    child: Stack(
                      children: [
                        const Positioned.fill(
                          child: CustomPaint(
                            painter: _RecoveryHeroPatternPainter(),
                          ),
                        ),
                        Positioned(
                          top: -32,
                          right: -32,
                          child: Container(
                            width: 176,
                            height: 176,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white.withValues(alpha: 0.05),
                            ),
                          ),
                        ),
                        Positioned(
                          bottom: -80,
                          left: -64,
                          child: Container(
                            width: 224,
                            height: 224,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: ov.secondaryContainer.withValues(
                                alpha: 0.20,
                              ),
                            ),
                          ),
                        ),
                        Padding(
                          padding: EdgeInsets.fromLTRB(
                            OvSpacing.pageMargin,
                            OvSpacing.gutterXl +
                                MediaQuery.viewPaddingOf(context).top,
                            OvSpacing.pageMargin,
                            40,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  IconButton(
                                    tooltip: MaterialLocalizations.of(context)
                                        .backButtonTooltip,
                                    onPressed: () => context.canPop()
                                        ? context.pop()
                                        : context.go('/vault-plus/settings'),
                                    style: IconButton.styleFrom(
                                      backgroundColor: const Color(0xFF0F172A)
                                          .withValues(alpha: 0.30),
                                      foregroundColor: Colors.white,
                                      fixedSize: const Size(36, 36),
                                      padding: EdgeInsets.zero,
                                    ),
                                    icon: const Icon(
                                      Symbols.arrow_back,
                                      size: 20,
                                    ),
                                  ),
                                  const SizedBox(width: OvSpacing.gutterSm),
                                  Flexible(
                                    child: Align(
                                      alignment: Alignment.centerRight,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: OvSpacing.gutterMd,
                                          vertical: OvSpacing.gutterXs,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF0F172A)
                                              .withValues(alpha: 0.35),
                                          borderRadius: BorderRadius.circular(
                                            OvRadius.full,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Container(
                                              width: 8,
                                              height: 8,
                                              decoration: const BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: Color(0xFF34D399),
                                              ),
                                            ),
                                            const SizedBox(
                                              width: OvSpacing.gutterXs,
                                            ),
                                            Flexible(
                                              child: Text(
                                                l10n.vaultPlusLocalAES256GCM,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: OpenVaultTheme.monoStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w600,
                                                  color: Colors.white,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: OvSpacing.gutterXl),
                              Row(
                                children: [
                                  Container(
                                    width: 48,
                                    height: 48,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF0F172A)
                                          .withValues(alpha: 0.25),
                                      borderRadius: BorderRadius.circular(
                                        OvRadius.md,
                                      ),
                                    ),
                                    child: const Icon(
                                      Symbols.lock_reset,
                                      size: 20,
                                      fill: 1,
                                      color: Color(0xFFFCD34D),
                                    ),
                                  ),
                                  const SizedBox(width: OvSpacing.gutterMd),
                                  Expanded(
                                    child: Text(
                                      l10n.vaultPlusChangeVaultPassphrase,
                                      style: textTheme.headlineMedium?.copyWith(
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: OvSpacing.gutterMd),
                              Text(
                                l10n.vaultPlusUpdateYourSafePassphraseSafeKeyIs,
                                style: textTheme.bodyMedium?.copyWith(
                                  color: Colors.white.withValues(alpha: 0.90),
                                  height: 1.45,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    OvSpacing.pageMargin,
                    OvSpacing.gutterXl,
                    OvSpacing.pageMargin,
                    0,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _OvFlatField(
                        label: l10n.vaultPlusCurrentPassphrase,
                        controller: _currentCtrl,
                        icon: Symbols.lock,
                        obscureText: _obscure,
                        trailing: IconButton(
                          tooltip: _obscure
                              ? l10n.autofillShowPassword
                              : l10n.autofillHidePassword,
                          onPressed: () => setState(() => _obscure = !_obscure),
                          constraints: const BoxConstraints.tightFor(
                            width: 36,
                            height: 36,
                          ),
                          padding: EdgeInsets.zero,
                          icon: Icon(
                            _obscure
                                ? Symbols.visibility
                                : Symbols.visibility_off,
                            size: 20,
                            color: ov.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(height: OvSpacing.gutterLg),
                      _OvFlatField(
                        label: l10n.vaultPlusNewPassphrase,
                        controller: _newCtrl,
                        icon: Symbols.key,
                        obscureText: _obscure,
                        badgeText: rawLevel.isNotEmpty
                            ? localizeStrengthLevel(rawLevel, l10n)
                            : null,
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: OvSpacing.gutterLg),
                      _OvFlatField(
                        label: l10n.vaultPlusConfirmNewPassphrase,
                        controller: _confirmCtrl,
                        icon: Symbols.check_circle,
                        obscureText: _obscure,
                        onSubmitted: (_) => _submit(),
                      ),
                      if (error != null) ...[
                        const SizedBox(height: OvSpacing.gutterLg),
                        Text(
                          error,
                          style: textTheme.bodySmall?.copyWith(color: ov.error),
                        ),
                      ],
                      const SizedBox(height: OvSpacing.gutterXl),
                      FilledButton(
                        onPressed: safe.isBusy ? null : () => _submit(),
                        style: FilledButton.styleFrom(
                          backgroundColor: ov.primaryContainer,
                          foregroundColor: ov.onPrimary,
                          minimumSize: const Size.fromHeight(48),
                          elevation: 0,
                          shape: const StadiumBorder(),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              l10n.vaultPlusUpdatePassphrase,
                              style: textTheme.titleMedium?.copyWith(
                                color: ov.onPrimary,
                              ),
                            ),
                            const SizedBox(width: OvSpacing.gutterXs),
                            if (safe.isBusy)
                              SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: ov.onPrimary,
                                ),
                              )
                            else
                              const Icon(Symbols.arrow_forward, size: 20),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Shared Stitch hero for Vault+ sub-screens (gradient, dot/grid
/// pattern, back + status pill, icon title, description, divider,
/// then [child] inside the hero).
class _VaultPlusSubHero extends StatelessWidget {
  const _VaultPlusSubHero({
    required this.onBack,
    required this.pillLabel,
    required this.pillDotColor,
    required this.icon,
    required this.title,
    required this.body,
    this.child,
    this.gradientColors,
    this.glowColor,
    this.iconColor = const Color(0xFFFCD34D),
  });

  final VoidCallback onBack;
  final String pillLabel;
  final Color pillDotColor;
  final IconData icon;
  final String title;
  final String body;
  final Widget? child;
  final List<Color>? gradientColors;
  final Color? glowColor;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _heroStatusBarStyle,
      child: Container(
        width: double.infinity,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors:
                gradientColors ??
                [
                  ov.primary,
                  ov.primaryContainer,
                  Color.lerp(ov.primaryContainer, Colors.white, 0.16)!,
                ],
          ),
          borderRadius: const BorderRadius.vertical(
            bottom: Radius.circular(OvRadius.heroBottom),
          ),
        ),
        child: Stack(
          children: [
            const Positioned.fill(
              child: CustomPaint(painter: _RecoveryHeroPatternPainter()),
            ),
            Positioned(
              top: -32,
              right: -32,
              child: Container(
                width: 176,
                height: 176,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.05),
                ),
              ),
            ),
            Positioned(
              bottom: -80,
              left: -64,
              child: Container(
                width: 224,
                height: 224,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: (glowColor ?? ov.secondaryContainer).withValues(
                    alpha: 0.20,
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                OvSpacing.pageMargin,
                OvSpacing.gutterXl + MediaQuery.viewPaddingOf(context).top,
                OvSpacing.pageMargin,
                40,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      IconButton(
                        tooltip: MaterialLocalizations.of(context)
                            .backButtonTooltip,
                        onPressed: onBack,
                        style: IconButton.styleFrom(
                          backgroundColor: const Color(0xFF0F172A)
                              .withValues(alpha: 0.30),
                          foregroundColor: Colors.white,
                          fixedSize: const Size(36, 36),
                          padding: EdgeInsets.zero,
                        ),
                        icon: const Icon(Symbols.arrow_back, size: 20),
                      ),
                      const SizedBox(width: OvSpacing.gutterSm),
                      Flexible(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: OvSpacing.gutterMd,
                              vertical: OvSpacing.gutterXs,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0F172A)
                                  .withValues(alpha: 0.35),
                              borderRadius: BorderRadius.circular(
                                OvRadius.full,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: pillDotColor,
                                  ),
                                ),
                                const SizedBox(width: OvSpacing.gutterXs),
                                Flexible(
                                  child: Text(
                                    pillLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: OpenVaultTheme.monoStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: OvSpacing.gutterXl),
                  Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: const Color(0xFF0F172A)
                              .withValues(alpha: 0.25),
                          borderRadius: BorderRadius.circular(OvRadius.md),
                        ),
                        child: Icon(icon, size: 20, fill: 1, color: iconColor),
                      ),
                      const SizedBox(width: OvSpacing.gutterMd),
                      Expanded(
                        child: Text(
                          title,
                          style: textTheme.headlineMedium?.copyWith(
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: OvSpacing.gutterMd),
                  Text(
                    body,
                    style: textTheme.bodyMedium?.copyWith(
                      color: Colors.white.withValues(alpha: 0.90),
                      height: 1.45,
                    ),
                  ),
                  if (child != null) ...[
                    const SizedBox(height: OvSpacing.gutterXl),
                    Container(
                      height: 1,
                      color: Colors.white.withValues(alpha: 0.20),
                    ),
                    const SizedBox(height: OvSpacing.gutterXl),
                    child!,
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Minimal one-page PDF (ASCII only) holding the recovery key, built
/// in RAM and written only where the user picks in the save dialog.
Uint8List _recoveryKeyPdfBytes(String code) {
  String esc(String t) =>
      t.replaceAll('\\', '\\\\').replaceAll('(', '\\(').replaceAll(')', '\\)');
  final lines = <String>[
    'BT /F1 20 Tf 56 760 Td (OpenVault - Vault+ Recovery Key) Tj ET',
    'BT /F1 11 Tf 56 728 Td (Keep this key offline. Anyone with it can recover Vault+.) Tj ET',
    'BT /F2 15 Tf 56 680 Td (${esc(code)}) Tj ET',
    'BT /F1 11 Tf 56 640 Td (OpenVault cannot reset this key for you.) Tj ET',
  ];
  final stream = lines.join('\n');
  final objects = <String>[
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] '
        '/Resources << /Font << /F1 4 0 R /F2 5 0 R >> >> /Contents 6 0 R >>',
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
    '<< /Type /Font /Subtype /Type1 /BaseFont /Courier-Bold >>',
    '<< /Length ${stream.length} >>\nstream\n$stream\nendstream',
  ];
  final out = StringBuffer('%PDF-1.4\n');
  final offsets = <int>[];
  for (var i = 0; i < objects.length; i++) {
    offsets.add(out.length);
    out.write('${i + 1} 0 obj\n${objects[i]}\nendobj\n');
  }
  final xref = out.length;
  out.write('xref\n0 ${objects.length + 1}\n0000000000 65535 f \n');
  for (final o in offsets) {
    out.write('${o.toString().padLeft(10, '0')} 00000 n \n');
  }
  out.write(
    'trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\n'
    'startxref\n$xref\n%%EOF',
  );
  return Uint8List.fromList(ascii.encode(out.toString()));
}

/// 129 | Vault+ · Khóa Khôi Phục Khẩn Cấp (Light)
class VaultPlusEmergencyKeyScreen extends ConsumerWidget {
  const VaultPlusEmergencyKeyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;
    final safe = ref.watch(vaultPlusStateProvider);
    final code = safe.safeRecoveryCode?.trim();
    final hasCode = code != null && code.isNotEmpty;

    return Scaffold(
      backgroundColor: ov.surface,
      body: DotWaveBackground(
        mode: ref.watch(dynamicBackgroundProvider),
        enabled: ref.watch(dynamicBgEnabledProvider),
        child: SafeArea(
          top: false,
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.only(bottom: OvSpacing.dockClearance),
            children: [
              _VaultPlusSubHero(
                onBack: () => context.canPop()
                    ? context.pop()
                    : context.go('/vault-plus/settings'),
                pillLabel: l10n.vaultPlus32CharacterRecoveryKey,
                pillDotColor: const Color(0xFFFCD34D),
                icon: Symbols.key,
                title: l10n.vaultPlusEmergencyRecoveryKey,
                body: l10n.vaultPlusNeverShareThisKeyOpenVaultCannot,
                child: _OvRecoveryKeyStrip(
                  code: hasCode ? code : null,
                  hasExistingKey: safe.hasRecoveryKey,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  OvSpacing.pageMargin,
                  OvSpacing.gutterXl,
                  OvSpacing.pageMargin,
                  0,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: !hasCode
                                ? null
                                : () {
                                    ref
                                        .read(
                                          clipboardCountdownProvider.notifier,
                                        )
                                        .copySensitive(
                                          label: 'Vault+ Recovery Key',
                                          value: code,
                                        );
                                    ScaffoldMessenger.of(context)
                                      ..clearSnackBars()
                                      ..showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            l10n.vaultPlusCopiedRecoveryKey,
                                          ),
                                        ),
                                      );
                                  },
                            style: FilledButton.styleFrom(
                              backgroundColor: ov.primaryContainer,
                              foregroundColor: ov.onPrimary,
                              minimumSize: const Size.fromHeight(48),
                              elevation: 0,
                              shape: const StadiumBorder(),
                            ),
                            icon: const Icon(Symbols.content_copy, size: 20),
                            label: Text(
                              l10n.vaultPlusCopyKey,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        const SizedBox(width: OvSpacing.gutterSm),
                        Expanded(
                          child: FilledButton.tonalIcon(
                            onPressed: !hasCode
                                ? null
                                : () async {
                                    final location = await getSaveLocation(
                                      suggestedName: 'openvault-vault-plus-recovery-key.pdf',
                                      acceptedTypeGroups: const [
                                        XTypeGroup(
                                          label: 'PDF',
                                          extensions: ['pdf'],
                                        ),
                                      ],
                                    );
                                    if (location == null) return;
                                    await XFile.fromData(
                                      _recoveryKeyPdfBytes(code),
                                      mimeType: 'application/pdf',
                                    ).saveTo(location.path);
                                  },
                            style: FilledButton.styleFrom(
                              minimumSize: const Size.fromHeight(48),
                              elevation: 0,
                              shape: const StadiumBorder(),
                            ),
                            icon: const Icon(Symbols.print, size: 20),
                            label: Text(
                              l10n.vaultPlusSavePrintPDF,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: OvSpacing.gutterLg),
                    OutlinedButton.icon(
                      onPressed: safe.isBusy
                          ? null
                          : () async {
                              // An existing key is never replaced by a
                              // stray tap, and the server requires the
                              // main master password before it swaps
                              // the wrapping: confirm + verify first,
                              // because the old saved copy stops
                              // working once the server accepts.
                              final pwCtrl = TextEditingController();
                              final masterPassword = await showDialog<String>(
                                context: context,
                                builder: (dialogContext) => AlertDialog(
                                  title: Text(
                                    l10n.vaultPlusRegenerateKeyConfirmTitle,
                                  ),
                                  content: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      if (safe.hasRecoveryKey)
                                        Text(
                                          l10n.vaultPlusRegenerateKeyConfirmBody,
                                        ),
                                      const SizedBox(height: 16),
                                      TextField(
                                        controller: pwCtrl,
                                        obscureText: true,
                                        autofocus: true,
                                        decoration: InputDecoration(
                                          labelText: l10n.masterPassword,
                                          hintText:
                                              l10n.settingsVerifyMasterPassword,
                                        ),
                                        onSubmitted: (value) =>
                                            Navigator.of(dialogContext)
                                                .pop(value),
                                      ),
                                    ],
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.of(dialogContext).pop(),
                                      child: Text(l10n.vaultCancel),
                                    ),
                                    FilledButton(
                                      onPressed: () =>
                                          Navigator.of(dialogContext)
                                              .pop(pwCtrl.text),
                                      child: Text(l10n.vaultPlusRegenerateKey),
                                    ),
                                  ],
                                ),
                              );
                              pwCtrl.dispose();
                              if (masterPassword == null ||
                                  masterPassword.isEmpty) {
                                return;
                              }
                              await ref
                                  .read(vaultPlusStateProvider.notifier)
                                  .regenerateRecoveryKey(
                                    masterPassword: masterPassword,
                                  );
                            },
                      style: OutlinedButton.styleFrom(
                        side: BorderSide.none,
                        minimumSize: const Size.fromHeight(48),
                        elevation: 0,
                        shape: const StadiumBorder(),
                      ),
                      icon: safe.isBusy
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Symbols.refresh, size: 20),
                      label: Text(l10n.vaultPlusRegenerateKey),
                    ),
                    const SizedBox(height: OvSpacing.gutterLg),
                    Row(
                      children: [
                        Icon(Symbols.warning, color: ov.warning, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            l10n.vaultPlusNeverShareThisKeyOpenVaultCannot,
                            style: textTheme.bodySmall?.copyWith(
                              color: ov.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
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
}

/// 130 | Vault+ · Khôi Phục Bằng Khóa (Light)
/// Rebuilt from the Stitch HTML Bùi pasted 2026-12-20: royal hero with
/// dot/grid pattern, recovery-key field inside the hero, then the new
/// master passphrase form. Recovery itself is the existing real flow
/// (`recoverWithKey`); no sample key is prefilled.
class VaultPlusRecoverScreen extends ConsumerStatefulWidget {
  const VaultPlusRecoverScreen({super.key});

  @override
  ConsumerState<VaultPlusRecoverScreen> createState() =>
      _VaultPlusRecoverScreenState();
}

class _VaultPlusRecoverScreenState
    extends ConsumerState<VaultPlusRecoverScreen> {
  final _keyCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  bool _regenerate = true;
  String? _localError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(vaultPlusStateProvider.notifier).clearError();
    });
  }

  @override
  void dispose() {
    _keyCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (ref.read(vaultPlusStateProvider).isBusy) return;
    if (_newCtrl.text != _confirmCtrl.text) {
      setState(() => _localError = context.l10n.vaultPlusPassphrasesDoNotMatch);
      return;
    }
    setState(() => _localError = null);
    final ok = await ref
        .read(vaultPlusStateProvider.notifier)
        .recoverWithKey(
          recoveryKey: _keyCtrl.text,
          newPassphrase: _newCtrl.text,
          regenerateKey: _regenerate,
        );
    if (ok && mounted) {
      context.go('/vault-plus');
    }
  }

  Widget _passwordField({
    required String label,
    required TextEditingController controller,
    required bool obscure,
    required VoidCallback onToggleObscure,
    TextInputAction textInputAction = TextInputAction.next,
    ValueChanged<String>? onSubmitted,
  }) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: textTheme.labelSmall?.copyWith(color: ov.onSurfaceVariant),
        ),
        const SizedBox(height: OvSpacing.gutterXs),
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: OvSpacing.gutterLg,
            vertical: OvSpacing.gutterXs,
          ),
          decoration: BoxDecoration(
            color: ov.surfaceContainerLow,
            borderRadius: BorderRadius.circular(OvRadius.lg),
          ),
          child: Row(
            children: [
              Icon(Symbols.key, size: 20, color: ov.primary),
              const SizedBox(width: OvSpacing.gutterSm),
              Expanded(
                child: TextField(
                  controller: controller,
                  obscureText: obscure,
                  autocorrect: false,
                  enableSuggestions: false,
                  textInputAction: textInputAction,
                  onSubmitted: onSubmitted,
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
              const SizedBox(width: OvSpacing.gutterSm),
              IconButton(
                tooltip: obscure
                    ? context.l10n.autofillShowPassword
                    : context.l10n.autofillHidePassword,
                onPressed: onToggleObscure,
                constraints: const BoxConstraints.tightFor(
                  width: 36,
                  height: 36,
                ),
                padding: EdgeInsets.zero,
                icon: Icon(
                  obscure ? Symbols.visibility : Symbols.visibility_off,
                  size: 20,
                  color: ov.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;
    final safe = ref.watch(vaultPlusStateProvider);
    final error =
        _localError ??
        (safe.lastError == null
            ? null
            : localizeVaultPlusError(safe.lastError!, l10n));

    return Scaffold(
      backgroundColor: ov.surface,
      body: DotWaveBackground(
        mode: ref.watch(dynamicBackgroundProvider),
        enabled: ref.watch(dynamicBgEnabledProvider),
        child: SafeArea(
          top: false,
          bottom: false,
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () => FocusScope.of(context).unfocus(),
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.only(bottom: OvSpacing.section),
              children: [
                // Royal hero (Stitch HTML): gradient, dot + grid pattern,
                // offline pill, title, divider, recovery-key field.
                AnnotatedRegion<SystemUiOverlayStyle>(
                  value: _heroStatusBarStyle,
                  child: Container(
                    width: double.infinity,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          ov.primary,
                          ov.primaryContainer,
                          Color.lerp(ov.primaryContainer, Colors.white, 0.16)!,
                        ],
                      ),
                      borderRadius: BorderRadius.vertical(
                        bottom: Radius.circular(OvRadius.heroBottom),
                      ),
                    ),
                    child: Stack(
                      children: [
                        const Positioned.fill(
                          child: CustomPaint(
                            painter: _RecoveryHeroPatternPainter(),
                          ),
                        ),
                        Positioned(
                          top: -32,
                          right: -32,
                          child: Container(
                            width: 176,
                            height: 176,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white.withValues(alpha: 0.05),
                            ),
                          ),
                        ),
                        Positioned(
                          bottom: -80,
                          left: -64,
                          child: Container(
                            width: 224,
                            height: 224,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: ov.secondaryContainer.withValues(
                                alpha: 0.20,
                              ),
                            ),
                          ),
                        ),
                        Padding(
                          padding: EdgeInsets.fromLTRB(
                            OvSpacing.pageMargin,
                            OvSpacing.gutterXl +
                                MediaQuery.viewPaddingOf(context).top,
                            OvSpacing.pageMargin,
                            40,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  IconButton(
                                    tooltip: MaterialLocalizations.of(context)
                                        .backButtonTooltip,
                                    onPressed: () => context.canPop()
                                        ? context.pop()
                                        : context.go('/vault-plus'),
                                    style: IconButton.styleFrom(
                                      backgroundColor: const Color(0xFF0F172A)
                                          .withValues(alpha: 0.30),
                                      foregroundColor: Colors.white,
                                      fixedSize: const Size(36, 36),
                                      padding: EdgeInsets.zero,
                                    ),
                                    icon: const Icon(
                                      Symbols.arrow_back,
                                      size: 20,
                                    ),
                                  ),
                                  const SizedBox(width: OvSpacing.gutterSm),
                                  Flexible(
                                    child: Align(
                                      alignment: Alignment.centerRight,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: OvSpacing.gutterMd,
                                          vertical: OvSpacing.gutterXs,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF0F172A)
                                              .withValues(alpha: 0.35),
                                          borderRadius: BorderRadius.circular(
                                            OvRadius.full,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Container(
                                              width: 8,
                                              height: 8,
                                              decoration: const BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: Color(0xFF34D399),
                                              ),
                                            ),
                                            const SizedBox(
                                              width: OvSpacing.gutterXs,
                                            ),
                                            Flexible(
                                              child: Text(
                                                l10n.vaultPlusOfflineRecovery,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: OpenVaultTheme.monoStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w600,
                                                  color: Colors.white,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: OvSpacing.gutterXl),
                              Row(
                                children: [
                                  Container(
                                    width: 48,
                                    height: 48,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF0F172A)
                                          .withValues(alpha: 0.25),
                                      borderRadius: BorderRadius.circular(
                                        OvRadius.md,
                                      ),
                                    ),
                                    child: const Icon(
                                      Symbols.history,
                                      size: 20,
                                      fill: 1,
                                      color: Color(0xFFFCD34D),
                                    ),
                                  ),
                                  const SizedBox(width: OvSpacing.gutterMd),
                                  Expanded(
                                    child: Text(
                                      l10n.vaultPlusRecoverWithKey,
                                      style: textTheme.headlineMedium?.copyWith(
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: OvSpacing.gutterMd),
                              Text(
                                l10n.vaultPlusEnterYour32CharRecoveryKey,
                                style: textTheme.bodyMedium?.copyWith(
                                  color: Colors.white.withValues(alpha: 0.90),
                                ),
                              ),
                              const SizedBox(height: OvSpacing.gutterXl),
                              Container(
                                height: 1,
                                color: Colors.white.withValues(alpha: 0.20),
                              ),
                              const SizedBox(height: OvSpacing.gutterXl),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: OvSpacing.gutterLg,
                                  vertical: OvSpacing.gutterSm,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0F172A)
                                      .withValues(alpha: 0.30),
                                  borderRadius: BorderRadius.circular(
                                    OvRadius.lg,
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      l10n.vaultPlusEnterRecoveryKey
                                          .toUpperCase(),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: textTheme.labelSmall?.copyWith(
                                        color: const Color(0xFFFDE68A),
                                        letterSpacing: 0.8,
                                      ),
                                    ),
                                    const SizedBox(height: OvSpacing.gutterXs),
                                    TextField(
                                      controller: _keyCtrl,
                                      autocorrect: false,
                                      enableSuggestions: false,
                                      textCapitalization:
                                          TextCapitalization.characters,
                                      textInputAction: TextInputAction.next,
                                      style: OpenVaultTheme.monoStyle(
                                        fontSize: 14,
                                        color: Colors.white,
                                      ).copyWith(letterSpacing: 0.8),
                                      decoration: InputDecoration(
                                        hintText: 'OVRK-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX',
                                        hintStyle: OpenVaultTheme.monoStyle(
                                          fontSize: 14,
                                          color: Colors.white.withValues(
                                            alpha: 0.50,
                                          ),
                                        ).copyWith(letterSpacing: 1.2),
                                        border: InputBorder.none,
                                        enabledBorder: InputBorder.none,
                                        focusedBorder: InputBorder.none,
                                        filled: false,
                                        isDense: true,
                                        contentPadding: EdgeInsets.zero,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    OvSpacing.pageMargin,
                    OvSpacing.gutterXl,
                    OvSpacing.pageMargin,
                    0,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _passwordField(
                        label: l10n.vaultPlusNewMasterPassphrase,
                        controller: _newCtrl,
                        obscure: _obscureNew,
                        onToggleObscure: () =>
                            setState(() => _obscureNew = !_obscureNew),
                      ),
                      const SizedBox(height: OvSpacing.gutterLg),
                      _passwordField(
                        label: l10n.vaultPlusConfirmNewPassphrase,
                        controller: _confirmCtrl,
                        obscure: _obscureConfirm,
                        onToggleObscure: () =>
                            setState(() => _obscureConfirm = !_obscureConfirm),
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _submit(),
                      ),
                      const SizedBox(height: OvSpacing.gutterLg),
                      InkWell(
                        onTap: () => setState(() => _regenerate = !_regenerate),
                        borderRadius: BorderRadius.circular(OvRadius.md),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: OvSpacing.gutterSm,
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 24,
                                height: 24,
                                decoration: BoxDecoration(
                                  color: _regenerate
                                      ? ov.primaryContainer
                                      : ov.surfaceContainerLow,
                                  borderRadius: BorderRadius.circular(
                                    OvRadius.sm,
                                  ),
                                ),
                                child: _regenerate
                                    ? Icon(
                                        Symbols.check,
                                        size: 16,
                                        color: ov.onPrimary,
                                      )
                                    : null,
                              ),
                              const SizedBox(width: OvSpacing.gutterMd),
                              Expanded(
                                child: Text(
                                  l10n.vaultPlusGenerateNewRecoveryKeyAfterRecovery,
                                  style: textTheme.bodyMedium,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (error != null) ...[
                        const SizedBox(height: OvSpacing.gutterSm),
                        Text(
                          error,
                          style: textTheme.bodySmall?.copyWith(color: ov.error),
                        ),
                      ],
                      const SizedBox(height: OvSpacing.gutterLg),
                      FilledButton(
                        onPressed: safe.isBusy ? null : _submit,
                        style: FilledButton.styleFrom(
                          backgroundColor: ov.primaryContainer,
                          foregroundColor: ov.onPrimary,
                          minimumSize: const Size.fromHeight(48),
                          elevation: 0,
                          shape: const StadiumBorder(),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              l10n.vaultPlusRecoverVault,
                              style: textTheme.titleMedium?.copyWith(
                                color: ov.onPrimary,
                              ),
                            ),
                            const SizedBox(width: OvSpacing.gutterXs),
                            if (safe.isBusy)
                              SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: ov.onPrimary,
                                ),
                              )
                            else
                              const Icon(Symbols.arrow_forward, size: 20),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Static dot + grid pattern inside the recovery hero (Stitch HTML:
/// 16px dots, 48px grid). Painted once, no animation.
class _RecoveryHeroPatternPainter extends CustomPainter {
  const _RecoveryHeroPatternPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final dotPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.125)
      ..style = PaintingStyle.fill;
    for (double y = 8; y < size.height; y += 16) {
      for (double x = 8; x < size.width; x += 16) {
        canvas.drawCircle(Offset(x, y), 1, dotPaint);
      }
    }
    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.033)
      ..strokeWidth = 1;
    for (double x = 0; x <= size.width; x += 48) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 0; y <= size.height; y += 48) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// 143 | Vault+ · Xóa Vĩnh Viễn Vault+ (Light)
class VaultPlusDeleteScreen extends ConsumerStatefulWidget {
  const VaultPlusDeleteScreen({super.key});

  @override
  ConsumerState<VaultPlusDeleteScreen> createState() =>
      _VaultPlusDeleteScreenState();
}

class _VaultPlusDeleteScreenState extends ConsumerState<VaultPlusDeleteScreen> {
  final _passCtrl = TextEditingController();
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(vaultPlusStateProvider.notifier).clearError();
    });
  }

  @override
  void dispose() {
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitDelete() async {
    final ok = await ref
        .read(vaultPlusStateProvider.notifier)
        .resetVaultPlus(confirmPassphrase: _passCtrl.text);
    if (ok && mounted) {
      context.go('/vault-plus');
    }
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;
    final safe = ref.watch(vaultPlusStateProvider);

    return Scaffold(
      backgroundColor: ov.surface,
      body: DotWaveBackground(
        mode: ref.watch(dynamicBackgroundProvider),
        enabled: ref.watch(dynamicBgEnabledProvider),
        child: SafeArea(
          top: false,
          bottom: false,
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () => FocusScope.of(context).unfocus(),
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.only(bottom: OvSpacing.dockClearance),
              children: [
                _VaultPlusSubHero(
                  onBack: () => context.canPop()
                      ? context.pop()
                      : context.go('/vault-plus'),
                  pillLabel: l10n.vaultPlusCannotBeUndone,
                  pillDotColor: const Color(0xFFFDA4AF),
                  icon: Symbols.delete_forever,
                  iconColor: const Color(0xFFFDA4AF),
                  title: l10n.vaultPlusPermanentlyDeleteVault,
                  body: l10n.vaultPlusThisErasesAllFilesFoldersAnd,
                  gradientColors: const [
                    Color(0xFF881337),
                    Color(0xFF9F1239),
                    Color(0xFF7F1D1D),
                  ],
                  glowColor: const Color(0xFFFB7185),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    OvSpacing.pageMargin,
                    OvSpacing.gutterXl,
                    OvSpacing.pageMargin,
                    0,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _OvFlatField(
                        label: l10n.vaultPlusMasterPassword,
                        controller: _passCtrl,
                        icon: Symbols.lock,
                        obscureText: _obscure,
                        onSubmitted: (_) => _submitDelete(),
                        trailing: IconButton(
                          tooltip: _obscure
                              ? l10n.autofillShowPassword
                              : l10n.autofillHidePassword,
                          onPressed: () => setState(() => _obscure = !_obscure),
                          constraints: const BoxConstraints.tightFor(
                            width: 36,
                            height: 36,
                          ),
                          padding: EdgeInsets.zero,
                          icon: Icon(
                            _obscure
                                ? Symbols.visibility
                                : Symbols.visibility_off,
                            size: 20,
                            color: ov.onSurfaceVariant,
                          ),
                        ),
                      ),
                      if (safe.lastError != null) ...[
                        const SizedBox(height: OvSpacing.gutterLg),
                        Text(
                          localizeVaultPlusError(safe.lastError!, l10n),
                          style: textTheme.bodySmall?.copyWith(color: ov.error),
                        ),
                      ],
                      const SizedBox(height: OvSpacing.gutterXl),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => context.canPop()
                                  ? context.pop()
                                  : context.go('/vault-plus'),
                              style: OutlinedButton.styleFrom(
                                side: BorderSide.none,
                                elevation: 0,
                                minimumSize: const Size.fromHeight(48),
                                shape: const StadiumBorder(),
                              ),
                              child: Text(
                                l10n.vaultCancel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          const SizedBox(width: OvSpacing.gutterSm),
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: _submitDelete,
                              style: FilledButton.styleFrom(
                                backgroundColor: ov.error,
                                foregroundColor: ov.onError,
                                elevation: 0,
                                minimumSize: const Size.fromHeight(48),
                                shape: const StadiumBorder(),
                              ),
                              icon: const Icon(
                                Symbols.delete_forever,
                                size: 20,
                              ),
                              label: Text(
                                l10n.vaultPlusDeleteForever,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Group 15 (Stitch 048-051) flat card: solid white / solid colour,
/// no border, gradient, shadow or glass blur (Bui rules).
class _OvFlatCard extends StatelessWidget {
  const _OvFlatCard({
    required this.color,
    required this.child,
    this.padding,
    this.onTap,
    this.radius = OvRadius.xl,
  });

  final Color color;
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(this.radius);
    final content = padding == null
        ? child
        : Padding(padding: padding!, child: child);
    return Material(
      color: color,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      elevation: 0,
      child: onTap == null
          ? content
          : InkWell(onTap: onTap, borderRadius: radius, child: content),
    );
  }
}

/// Stitch field pattern (106): label above, matte rounded-2xl container,
/// transparent input, optional strength badge pill. No nested boxy outline.
class _OvFlatField extends StatelessWidget {
  const _OvFlatField({
    required this.label,
    required this.controller,
    required this.icon,
    this.obscureText = false,
    this.badgeText,
    this.trailing,
    this.onChanged,
    this.onSubmitted,
  });

  final String label;
  final TextEditingController controller;
  final IconData icon;
  final bool obscureText;
  final String? badgeText;
  final Widget? trailing;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: textTheme.labelSmall?.copyWith(color: ov.primary),
        ),
        const SizedBox(height: OvSpacing.gutterXs),
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: OvSpacing.gutterLg,
            vertical: OvSpacing.gutterXs,
          ),
          decoration: BoxDecoration(
            color: ov.surfaceContainerLow,
            borderRadius: BorderRadius.circular(OvRadius.lg),
          ),
          child: Row(
            children: [
              Icon(icon, size: 20, color: ov.primary),
              const SizedBox(width: OvSpacing.gutterSm),
              Expanded(
                child: TextField(
                  controller: controller,
                  obscureText: obscureText,
                  onChanged: onChanged,
                  onSubmitted: onSubmitted,
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
              if (badgeText != null) ...[
                const SizedBox(width: OvSpacing.gutterSm),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: ov.successSoft,
                    borderRadius: BorderRadius.circular(OvRadius.full),
                  ),
                  child: Text(
                    badgeText!,
                    style: textTheme.labelSmall?.copyWith(color: ov.success),
                  ),
                ),
              ],
              ?trailing,
            ],
          ),
        ),
      ],
    );
  }
}

/// Stitch 036: recovery key in a dark slate strip, two centred mono lines
/// split on a group boundary so no 4-char group wraps mid-group.
class _OvRecoveryKeyStrip extends StatelessWidget {
  const _OvRecoveryKeyStrip({required this.code, this.hasExistingKey = false});
  final String? code;
  final bool hasExistingKey;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final textTheme = Theme.of(context).textTheme;
    final groups = (code ?? '')
        .split('-')
        .where((g) => g.isNotEmpty)
        .toList(growable: false);
    final half = (groups.length / 2).ceil();
    final lines = groups.isEmpty
        ? const <String>[]
        : [
            groups.take(half).join('-'),
            if (groups.length > half) groups.skip(half).join('-'),
          ];
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: OvSpacing.gutterLg,
        vertical: OvSpacing.gutterLg,
      ),
      decoration: BoxDecoration(
        color: ov.inverseSurface,
        borderRadius: BorderRadius.circular(OvRadius.lg),
      ),
      child: lines.isEmpty
          ? hasExistingKey
                ? Column(
                    children: [
                      Icon(
                        Symbols.check_circle,
                        color: ov.surfaceContainerLowest,
                        size: 20,
                      ),
                      const SizedBox(height: OvSpacing.gutterSm),
                      Text(
                        context.l10n.vaultPlusRecoveryKeyAlreadyExists,
                        textAlign: TextAlign.center,
                        style: textTheme.titleSmall?.copyWith(
                          color: ov.surfaceContainerLowest,
                        ),
                      ),
                      const SizedBox(height: OvSpacing.gutterXs),
                      Text(
                        context.l10n.vaultPlusRecoveryKeyAlreadyExistsBody,
                        textAlign: TextAlign.center,
                        style: textTheme.bodySmall?.copyWith(
                          color: ov.surfaceContainerLowest,
                        ),
                      ),
                    ],
                  )
                : Text(
                    context.l10n.vaultPlusRecoveryKeyIsNotAvailableIn,
                    textAlign: TextAlign.center,
                    style: textTheme.bodySmall?.copyWith(
                      color: ov.surfaceContainerLowest,
                    ),
                  )
          : Column(
              children: [
                for (final line in lines)
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SelectableText(
                      line,
                      maxLines: 1,
                      style: OpenVaultTheme.monoStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: ov.surfaceContainerLowest,
                      ).copyWith(letterSpacing: 2),
                    ),
                  ),
              ],
            ),
    );
  }
}
