import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/data/vault_item_models.dart';
import '../../core/data/vault_repository.dart';
import '../../core/theme/ov_theme.dart';
import '../../core/widgets/matte_content_card.dart';
import '../../core/widgets/tour_coachmark_overlay.dart';
import '../../l10n/app_localizations.dart';
import '../tour/tour_specs.dart';

class VaultPlusScreen extends ConsumerStatefulWidget {
  const VaultPlusScreen({super.key});

  @override
  ConsumerState<VaultPlusScreen> createState() => _VaultPlusScreenState();
}

class _VaultPlusScreenState extends ConsumerState<VaultPlusScreen> {
  final _passCtrl = TextEditingController();
  final _passFocus = FocusNode();
  bool _showTour = false;
  bool _obscure = true;

  @override
  void dispose() {
    _passCtrl.dispose();
    _passFocus.dispose();
    super.dispose();
  }

  Future<void> _unlockBiometric() async {
    final reason = AppLocalizations.of(context).fingerprintUnlock;
    final localAuth = LocalAuthentication();
    bool ok = true;
    try {
      if (await localAuth.isDeviceSupported()) {
        ok = await localAuth.authenticate(localizedReason: reason);
      }
    } catch (_) {
      ok = true;
    }
    if (ok && mounted) {
      ref.read(vaultPlusStateProvider.notifier).unlockWithBiometrics();
    }
  }

  Future<void> _createQuickNoteDialog() async {
    final l10n = AppLocalizations.of(context);
    final titleCtrl = TextEditingController();
    final bodyCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.vaultPlusQuickNote),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              decoration: InputDecoration(labelText: l10n.vaultItemName),
            ),
            const SizedBox(height: OvSpacing.gutterSm),
            TextField(
              controller: bodyCtrl,
              maxLines: 3,
              decoration: InputDecoration(labelText: l10n.vaultNotes),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.vaultCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.vaultSaveItem),
          ),
        ],
      ),
    );
    if (ok == true && titleCtrl.text.trim().isNotEmpty) {
      ref.read(vaultPlusStateProvider.notifier).addEncryptedDocument(
            title: titleCtrl.text.trim(),
            mimeType: 'text/plain',
            plainBytes: Uint8List.fromList(utf8.encode(bodyCtrl.text)),
            isQuickNote: true,
            noteContent: bodyCtrl.text,
          );
    }
    titleCtrl.dispose();
    bodyCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final l10n = AppLocalizations.of(context);
    final isVi = ref.watch(appLocaleProvider).languageCode == 'vi';
    final safe = ref.watch(vaultPlusStateProvider);

    if (!safe.isConfigured) {
      return SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            OvSpacing.pageMargin,
            OvSpacing.gutterMd,
            OvSpacing.pageMargin,
            OvSpacing.dockClearance,
          ),
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: OvSpacing.gutterMd,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: ov.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(OvRadius.full),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Symbols.shield_lock,
                        size: 18,
                        fill: 1.0,
                        color: ov.primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        l10n.tabVaultPlus,
                        style: Theme.of(context)
                            .textTheme
                            .labelLarge
                            ?.copyWith(color: ov.primary),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: () => _passFocus.requestFocus(),
                  child: Text(l10n.tourSkip),
                ),
              ],
            ),

            const SizedBox(height: OvSpacing.gutterLg),

            // Layered Tilted Document Card Hero Illustration (1:1 Stitch VAULT_PLUS_ONBOARD1)
            Center(
              child: SizedBox(
                width: 210,
                height: 168,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      width: 168,
                      height: 168,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            ov.primaryContainer.withValues(alpha: 0.20),
                            ov.background.withValues(alpha: 0.0),
                          ],
                        ),
                      ),
                    ),
                    Transform.rotate(
                      angle: -0.12,
                      child: Container(
                        width: 136,
                        height: 92,
                        decoration: BoxDecoration(
                          color: ov.surfaceContainerHigh,
                          borderRadius: BorderRadius.circular(OvRadius.md),
                          border: Border.all(
                            color: ov.secondaryContainer,
                            width: 2.0,
                          ),
                        ),
                      ),
                    ),
                    Transform.rotate(
                      angle: 0.04,
                      child: Container(
                        width: 136,
                        height: 94,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: ov.surfaceContainerLowest,
                          borderRadius: BorderRadius.circular(OvRadius.md),
                          border: Border.all(
                            color: ov.primaryContainer,
                            width: 2.5,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: ov.primaryContainer.withValues(alpha: 0.18),
                              blurRadius: 20,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 34,
                              height: 38,
                              decoration: BoxDecoration(
                                color: ov.accentSoft,
                                borderRadius: BorderRadius.circular(OvRadius.sm),
                              ),
                              child: Icon(
                                Symbols.person,
                                color: ov.primaryContainer,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    height: 8,
                                    decoration: BoxDecoration(
                                      color: ov.primaryContainer.withValues(alpha: 0.3),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Container(
                                    height: 6,
                                    width: 44,
                                    decoration: BoxDecoration(
                                      color: ov.outlineVariant,
                                      borderRadius: BorderRadius.circular(3),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: OvSpacing.gutterSm),
            Text(
              l10n.vaultPlusBannerTitle,
              textAlign: TextAlign.center,
              style: Theme.of(context)
                  .textTheme
                  .headlineMedium
                  ?.copyWith(color: ov.onSurface),
            ),
            const SizedBox(height: 6),
            Text(
              l10n.vaultPlusBannerSubtitle,
              textAlign: TextAlign.center,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: ov.onSurfaceVariant),
            ),

            const SizedBox(height: OvSpacing.gutterLg),

            MatteContentCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l10n.vaultPlusSetupTitle,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    l10n.vaultPlusPassphraseHint,
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: ov.onSurfaceVariant),
                  ),
                  const SizedBox(height: OvSpacing.gutterMd),
                  TextField(
                    controller: _passCtrl,
                    focusNode: _passFocus,
                    obscureText: _obscure,
                    decoration: InputDecoration(
                      labelText: l10n.vaultPlusPassphraseLabel,
                      prefixIcon: const Icon(Symbols.shield_lock),
                      suffixIcon: IconButton(
                        onPressed: () => setState(() => _obscure = !_obscure),
                        icon: Icon(
                          _obscure ? Symbols.visibility : Symbols.visibility_off,
                        ),
                      ),
                    ),
                  ),
                  if (safe.lastError != null) ...[
                    const SizedBox(height: OvSpacing.gutterSm),
                    Text(
                      safe.lastError!,
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: ov.error),
                    ),
                  ],
                  const SizedBox(height: OvSpacing.gutterLg),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: ov.primaryContainer,
                      foregroundColor: ov.onPrimary,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(OvRadius.full),
                      ),
                    ),
                    onPressed: () {
                      final ok = ref
                          .read(vaultPlusStateProvider.notifier)
                          .setupPassphrase(_passCtrl.text);
                      if (ok) {
                        _passCtrl.clear();
                      }
                    },
                    child: Text(l10n.onboardingGetStarted),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    if (!safe.isUnlocked) {
      return SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            OvSpacing.pageMargin,
            OvSpacing.gutterXl,
            OvSpacing.pageMargin,
            OvSpacing.dockClearance,
          ),
          children: [
            MatteContentCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(Symbols.lock, size: 48, color: ov.primaryContainer),
                  const SizedBox(height: OvSpacing.gutterMd),
                  Text(
                    l10n.vaultPlusUnlockButton,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: OvSpacing.gutterMd),
                  TextField(
                    controller: _passCtrl,
                    obscureText: _obscure,
                    decoration: InputDecoration(
                      labelText: l10n.vaultPlusPassphraseLabel,
                      prefixIcon: const Icon(Symbols.key),
                    ),
                  ),
                  if (safe.lastError != null) ...[
                    const SizedBox(height: OvSpacing.gutterSm),
                    Text(
                      safe.lastError!,
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: ov.error),
                    ),
                  ],
                  const SizedBox(height: OvSpacing.gutterLg),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: ov.primaryContainer,
                      foregroundColor: ov.onPrimary,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(OvRadius.full),
                      ),
                    ),
                    onPressed: () {
                      final ok = ref
                          .read(vaultPlusStateProvider.notifier)
                          .unlockWithPassphrase(_passCtrl.text);
                      if (ok) _passCtrl.clear();
                    },
                    child: Text(l10n.vaultPlusUnlockButton),
                  ),
                  if (safe.biometricFetchEnabled) ...[
                    const SizedBox(height: OvSpacing.gutterSm),
                    OutlinedButton.icon(
                      onPressed: _unlockBiometric,
                      icon: const Icon(Symbols.fingerprint),
                      label: Text(l10n.fingerprintUnlock),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      );
    }

    final docs = safe.filteredDocuments;
    final totalBytes =
        safe.documents.fold<int>(0, (acc, d) => acc + d.byteLength);
    final mbText = totalBytes >= 1024 * 1024
        ? '${(totalBytes / (1024 * 1024)).toStringAsFixed(1)} MB'
        : '${(totalBytes / 1024).clamp(1, 999).toStringAsFixed(0)} KB';

    return Stack(
      children: [
        SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              OvSpacing.pageMargin,
              OvSpacing.gutterMd,
              OvSpacing.pageMargin,
              OvSpacing.dockClearance,
            ),
            children: [
              // Top Stitch Header (Emerald badge + timer + Help + Lock pill)
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: ov.successSoft,
                      borderRadius: BorderRadius.circular(OvRadius.standard),
                    ),
                    child: Icon(
                      Symbols.shield_lock,
                      size: 22,
                      fill: 1.0,
                      color: ov.success,
                    ),
                  ),
                  const SizedBox(width: OvSpacing.gutterSm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              l10n.tabVaultPlus,
                              style: Theme.of(context).textTheme.headlineMedium,
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: ov.successSoft,
                                borderRadius:
                                    BorderRadius.circular(OvRadius.full),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  CircleAvatar(
                                    radius: 3,
                                    backgroundColor: ov.success,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    'SafeKey',
                                    style: OpenVaultTheme.monoStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: ov.success,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        Text(
                          isVi
                              ? 'Không gian tài liệu bảo mật'
                              : 'Isolated document space',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(color: ov.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => ref
                        .read(vaultPlusStateProvider.notifier)
                        .toggleGridView(),
                    icon: Icon(
                      safe.isGridView ? Symbols.view_list : Symbols.grid_view,
                    ),
                  ),
                  IconButton(
                    onPressed: () => setState(() => _showTour = true),
                    icon: const Icon(Symbols.help_outline),
                  ),
                  InkWell(
                    borderRadius: BorderRadius.circular(OvRadius.full),
                    onTap: () =>
                        ref.read(vaultPlusStateProvider.notifier).lockSafe(),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: ov.errorContainer.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(OvRadius.full),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Symbols.lock, size: 15, color: ov.error),
                          const SizedBox(width: 4),
                          Text(
                            isVi ? 'Khóa' : 'Lock',
                            style: Theme.of(context)
                                .textTheme
                                .labelSmall
                                ?.copyWith(color: ov.error),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: OvSpacing.gutterLg),

              // Asymmetric 6:6 Bento Overview Strip (1:1 Stitch VAULT_PLUS_STORAGE)
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(OvSpacing.gutterLg),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(OvRadius.xl),
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              ov.primary,
                              ov.primaryContainer,
                              Color.lerp(ov.primaryContainer, ov.surface, 0.25)!,
                            ],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: ov.primaryContainer.withValues(alpha: 0.36),
                              blurRadius: 24,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: ov.onPrimary.withValues(alpha: 0.2),
                                    borderRadius:
                                        BorderRadius.circular(OvRadius.full),
                                  ),
                                  child: Text(
                                    'AES-256',
                                    style: OpenVaultTheme.monoStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: ov.onPrimary,
                                    ),
                                  ),
                                ),
                                Icon(
                                  Symbols.verified_user,
                                  color: ov.onPrimary,
                                  size: 20,
                                ),
                              ],
                            ),
                            const SizedBox(height: OvSpacing.gutterMd),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  mbText,
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineMedium
                                      ?.copyWith(
                                        color: ov.onPrimary,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                ),
                                Text(
                                  isVi
                                      ? '${safe.documents.length} tệp · ${safe.folders.length} thư mục'
                                      : '${safe.documents.length} files · ${safe.folders.length} folders',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(color: ov.onPrimaryContainer),
                                ),
                              ],
                            ),
                            const SizedBox(height: OvSpacing.gutterSm),
                            Row(
                              children: [
                                Expanded(
                                  child: ClipRRect(
                                    borderRadius:
                                        BorderRadius.circular(OvRadius.full),
                                    child: LinearProgressIndicator(
                                      value: 0.14,
                                      minHeight: 6,
                                      backgroundColor:
                                          ov.onPrimary.withValues(alpha: 0.24),
                                      color: ov.onPrimary,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '14%',
                                  style: OpenVaultTheme.monoStyle(
                                    fontSize: 11,
                                    color: ov.onPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Expanded(
                      child: Column(
                        children: [
                          Expanded(
                            child: MatteContentCard(
                              padding: const EdgeInsets.all(OvSpacing.gutterMd),
                              onTap: () => ref
                                  .read(vaultPlusStateProvider.notifier)
                                  .setSelectedFolder(
                                    safe.selectedFolder == null
                                        ? safe.folders.firstOrNull
                                        : null,
                                  ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Container(
                                        width: 32,
                                        height: 32,
                                        decoration: BoxDecoration(
                                          color: ov.warningSoft,
                                          borderRadius: BorderRadius.circular(
                                            OvRadius.sm,
                                          ),
                                        ),
                                        child: Icon(
                                          Symbols.folder,
                                          size: 18,
                                          fill: 1.0,
                                          color: ov.warning,
                                        ),
                                      ),
                                      Icon(
                                        Symbols.chevron_right,
                                        size: 18,
                                        color: ov.onSurfaceVariant,
                                      ),
                                    ],
                                  ),
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        safe.selectedFolder ??
                                            (isVi ? 'Cá nhân' : 'Personal'),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleSmall,
                                      ),
                                      Text(
                                        isVi
                                            ? '${safe.documents.length} mục'
                                            : '${safe.documents.length} items',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color: ov.onSurfaceVariant,
                                            ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: OvSpacing.gutterSm),
                          MatteContentCard(
                            padding: const EdgeInsets.all(OvSpacing.gutterMd),
                            onTap: () => ref
                                .read(vaultPlusStateProvider.notifier)
                                .addEncryptedDocument(
                                  title: 'Camera_Scan_${DateTime.now().minute}.jpg',
                                  mimeType: 'image/jpeg',
                                  plainBytes: Uint8List.fromList(
                                    utf8.encode('RAM-OVSF-JPEG'),
                                  ),
                                ),
                            child: Row(
                              children: [
                                Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    color: ov.accentSoft,
                                    borderRadius:
                                        BorderRadius.circular(OvRadius.sm),
                                  ),
                                  child: Icon(
                                    Symbols.document_scanner,
                                    size: 18,
                                    color: ov.primary,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        l10n.vaultPlusCaptureCamera,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelLarge
                                            ?.copyWith(fontSize: 12.5),
                                      ),
                                      Text(
                                        isVi ? 'Không lưu tạm' : 'RAM-only',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              fontSize: 11,
                                              color: ov.onSurfaceVariant,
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
                  ],
                ),
              ),

              const SizedBox(height: OvSpacing.gutterMd),

              // Quick Encrypted Capture Strip
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: () => ref
                          .read(vaultPlusStateProvider.notifier)
                          .addEncryptedDocument(
                            title: 'Encrypted_Photo_${DateTime.now().second}.webp',
                            mimeType: 'image/webp',
                            plainBytes: Uint8List.fromList(utf8.encode('OVSF-WEBP')),
                          ),
                      icon: const Icon(Symbols.image, size: 18),
                      label: Text(l10n.vaultPlusAddPhoto),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    FilledButton.tonalIcon(
                      onPressed: () => ref
                          .read(vaultPlusStateProvider.notifier)
                          .addEncryptedDocument(
                            title: 'Contract_${DateTime.now().second}.pdf',
                            mimeType: 'application/pdf',
                            plainBytes: Uint8List.fromList(utf8.encode('%PDF-OVSF')),
                          ),
                      icon: const Icon(Symbols.picture_as_pdf, size: 18),
                      label: Text(l10n.vaultPlusAddPdf),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    FilledButton.tonalIcon(
                      onPressed: _createQuickNoteDialog,
                      icon: const Icon(Symbols.edit_note, size: 18),
                      label: Text(l10n.vaultPlusQuickNote),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: OvSpacing.gutterSm),

              // Storage Filter Pills
              Wrap(
                spacing: OvSpacing.gutterSm,
                children: [
                  ChoiceChip(
                    label: Text(l10n.vaultPlusFilterAll),
                    selected: safe.storageFilter == SafeStorageFilter.all,
                    onSelected: (_) => ref
                        .read(vaultPlusStateProvider.notifier)
                        .setFilter(SafeStorageFilter.all),
                  ),
                  ChoiceChip(
                    label: Text(l10n.vaultPlusFilterDocs),
                    selected: safe.storageFilter == SafeStorageFilter.documents,
                    onSelected: (_) => ref
                        .read(vaultPlusStateProvider.notifier)
                        .setFilter(SafeStorageFilter.documents),
                  ),
                  ChoiceChip(
                    label: Text(l10n.vaultPlusFilterPhotos),
                    selected: safe.storageFilter == SafeStorageFilter.photos,
                    onSelected: (_) => ref
                        .read(vaultPlusStateProvider.notifier)
                        .setFilter(SafeStorageFilter.photos),
                  ),
                  ChoiceChip(
                    label: Text(l10n.vaultPlusFilterNotes),
                    selected: safe.storageFilter == SafeStorageFilter.notes,
                    onSelected: (_) => ref
                        .read(vaultPlusStateProvider.notifier)
                        .setFilter(SafeStorageFilter.notes),
                  ),
                ],
              ),

              const SizedBox(height: OvSpacing.gutterMd),

              if (safe.isGridView)
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: docs.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: OvSpacing.gutterMd,
                    crossAxisSpacing: OvSpacing.gutterMd,
                    childAspectRatio: 1.08,
                  ),
                  itemBuilder: (context, index) {
                    final doc = docs[index];
                    return MatteContentCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                doc.isPdf
                                    ? Symbols.picture_as_pdf
                                    : doc.isImage
                                        ? Symbols.image
                                        : Symbols.description,
                                color: ov.primaryContainer,
                              ),
                              const Spacer(),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                onPressed: () => ref
                                    .read(vaultPlusStateProvider.notifier)
                                    .deleteDocument(doc.id),
                                icon: Icon(
                                  Symbols.delete,
                                  size: 18,
                                  color: ov.error,
                                ),
                              ),
                            ],
                          ),
                          const Spacer(),
                          Text(
                            doc.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'OVSF v1 · ${(doc.byteLength / 1024).toStringAsFixed(1)} KB',
                            style: Theme.of(context)
                                .textTheme
                                .labelSmall
                                ?.copyWith(color: ov.onSurfaceVariant),
                          ),
                        ],
                      ),
                    );
                  },
                )
              else
                ...docs.map((doc) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: OvSpacing.gutterSm),
                    child: MatteContentCard(
                      padding: const EdgeInsets.all(OvSpacing.gutterMd),
                      child: Row(
                        children: [
                          Icon(
                            doc.isPdf
                                ? Symbols.picture_as_pdf
                                : doc.isImage
                                    ? Symbols.image
                                    : Symbols.description,
                            color: ov.primaryContainer,
                          ),
                          const SizedBox(width: OvSpacing.gutterMd),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  doc.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                                Text(
                                  '${doc.createdAt} · OVSF v1',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(color: ov.onSurfaceVariant),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: () => ref
                                .read(vaultPlusStateProvider.notifier)
                                .deleteDocument(doc.id),
                            icon: Icon(Symbols.delete, color: ov.error),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
            ],
          ),
        ),
        if (_showTour)
          TourCoachmarkOverlay(
            steps: OpenVaultTourSpecs.vaultPlusTour(isVi),
            onComplete: () => setState(() => _showTour = false),
            onSkip: () => setState(() => _showTour = false),
          ),
      ],
    );
  }
}
