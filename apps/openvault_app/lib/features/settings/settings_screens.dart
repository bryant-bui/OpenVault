import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/data/vault_repository.dart';
import '../../core/theme/ov_theme.dart';
import '../../core/widgets/dot_wave_background.dart';
import '../../core/widgets/matte_content_card.dart';
import '../../l10n/app_localizations.dart';

enum SettingsSection {
  general,
  security,
  autofill,
  backup,
  devices,
  sync,
  recovery,
  about,
  signOut,
}

class SettingsHubScreen extends ConsumerWidget {
  const SettingsHubScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ov = context.ov;
    final l10n = AppLocalizations.of(context);
    final auth = ref.watch(authStateProvider);

    final sections = [
      (SettingsSection.general, Symbols.palette, l10n.settingsGeneral),
      (SettingsSection.security, Symbols.shield_lock, l10n.settingsSecurity),
      (SettingsSection.autofill, Symbols.phishing, l10n.settingsAutofill),
      (SettingsSection.backup, Symbols.backup, l10n.settingsBackup),
      (SettingsSection.devices, Symbols.devices, l10n.settingsDevices),
      (SettingsSection.sync, Symbols.sync, l10n.settingsSync),
      (SettingsSection.recovery, Symbols.key, l10n.settingsRecovery),
      (SettingsSection.about, Symbols.info, l10n.settingsAbout),
      (SettingsSection.signOut, Symbols.logout, l10n.settingsSignOut),
    ];

    return Scaffold(
      backgroundColor: ov.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(l10n.settingsTitle),
      ),
      body: DotWaveBackground(
        mode: ref.watch(dynamicBackgroundProvider),
        enabled: ref.watch(dynamicBgEnabledProvider),
        child: ListView(
          padding: const EdgeInsets.all(OvSpacing.pageMargin),
          children: [
            MatteContentCard(
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: ov.accentSoft,
                    child: Text(
                      (auth.email.isNotEmpty ? auth.email[0] : 'O').toUpperCase(),
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(color: ov.primaryContainer),
                    ),
                  ),
                  const SizedBox(width: OvSpacing.gutterMd),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          auth.email.isNotEmpty ? auth.email : 'hoangphi@openvault.io',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        Text(
                          auth.serverUrl,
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
                ],
              ),
            ),
            const SizedBox(height: OvSpacing.gutterMd),
            ...sections.map((entry) {
              final isDanger = entry.$1 == SettingsSection.signOut;
              return Padding(
                padding: const EdgeInsets.only(bottom: OvSpacing.gutterSm),
                child: MatteContentCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: OvSpacing.gutterLg,
                    vertical: OvSpacing.gutterMd,
                  ),
                  onTap: () {
                    if (isDanger) {
                      ref.read(authStateProvider.notifier).signOut();
                      context.go('/auth/login');
                      return;
                    }
                    context.push('/settings/${entry.$1.name}');
                  },
                  child: Row(
                    children: [
                      Icon(
                        entry.$2,
                        color: isDanger ? ov.error : ov.primaryContainer,
                      ),
                      const SizedBox(width: OvSpacing.gutterMd),
                      Expanded(
                        child: Text(
                          entry.$3,
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                color: isDanger ? ov.error : ov.onSurface,
                              ),
                        ),
                      ),
                      const Icon(Symbols.chevron_right),
                    ],
                  ),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}

class SettingsDetailScreen extends ConsumerStatefulWidget {
  const SettingsDetailScreen({super.key, required this.sectionName});
  final String sectionName;

  @override
  ConsumerState<SettingsDetailScreen> createState() =>
      _SettingsDetailScreenState();
}

class _SettingsDetailScreenState extends ConsumerState<SettingsDetailScreen> {
  final _domainCtrl = TextEditingController();
  final _backupPwCtrl = TextEditingController();
  String? _exportedBackup;

  @override
  void dispose() {
    _domainCtrl.dispose();
    _backupPwCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final l10n = AppLocalizations.of(context);
    final locale = ref.watch(appLocaleProvider);
    final isVi = locale.languageCode == 'vi';
    final section = SettingsSection.values.firstWhere(
      (s) => s.name == widget.sectionName,
      orElse: () => SettingsSection.general,
    );

    final title = switch (section) {
      SettingsSection.general => l10n.settingsGeneral,
      SettingsSection.security => l10n.settingsSecurity,
      SettingsSection.autofill => l10n.settingsAutofill,
      SettingsSection.backup => l10n.settingsBackup,
      SettingsSection.devices => l10n.settingsDevices,
      SettingsSection.sync => l10n.settingsSync,
      SettingsSection.recovery => l10n.settingsRecovery,
      SettingsSection.about => l10n.settingsAbout,
      SettingsSection.signOut => l10n.settingsSignOut,
    };

    return Scaffold(
      backgroundColor: ov.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(title),
      ),
      body: DotWaveBackground(
        mode: ref.watch(dynamicBackgroundProvider),
        enabled: ref.watch(dynamicBgEnabledProvider),
        child: ListView(
          padding: const EdgeInsets.all(OvSpacing.pageMargin),
          children: [
            if (section == SettingsSection.general) _buildGeneral(context, isVi, locale),
            if (section == SettingsSection.security) _buildSecurity(context, isVi),
            if (section == SettingsSection.autofill) _buildAutofill(context, isVi),
            if (section == SettingsSection.backup) _buildBackup(context, isVi),
            if (section == SettingsSection.devices) _buildDevices(context, isVi),
            if (section == SettingsSection.sync) _buildSync(context, isVi),
            if (section == SettingsSection.recovery) _buildRecovery(context, isVi),
            if (section == SettingsSection.about) _buildAbout(context, isVi),
          ],
        ),
      ),
    );
  }

  Widget _buildGeneral(BuildContext context, bool isVi, Locale locale) {
    final l10n = AppLocalizations.of(context);
    final preset = ref.watch(accentPresetProvider);
    final auth = ref.watch(authStateProvider);
    final bgMode = ref.watch(dynamicBackgroundProvider);
    final bgEnabled = ref.watch(dynamicBgEnabledProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MatteContentCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isVi ? 'Ngôn ngữ (VI / EN)' : 'Language (VI / EN)',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: OvSpacing.gutterSm),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'vi', label: Text('Tiếng Việt')),
                  ButtonSegment(value: 'en', label: Text('English')),
                ],
                selected: {locale.languageCode},
                onSelectionChanged: (sel) => ref
                    .read(appLocaleProvider.notifier)
                    .select(Locale(sel.first)),
              ),
              const Divider(height: 28),
              Text(
                isVi ? 'Màu chủ đạo (6 tùy chọn)' : 'Accent Palette (6 Presets)',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: OvSpacing.gutterSm),
              Wrap(
                spacing: OvSpacing.gutterSm,
                runSpacing: OvSpacing.gutterSm,
                children: OpenVaultAccentPreset.values.map((p) {
                  return ChoiceChip(
                    avatar: CircleAvatar(backgroundColor: p.container, radius: 8),
                    label: Text(isVi ? p.labelVi : p.labelEn),
                    selected: preset == p,
                    onSelected: (_) =>
                        ref.read(accentPresetProvider.notifier).select(p),
                  );
                }).toList(),
              ),
              const Divider(height: 28),
              Text(
                l10n.settingsAppIcon,
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: OvSpacing.gutterSm),
              Wrap(
                spacing: OvSpacing.gutterSm,
                children: OpenVaultAppIcon.values.map((ic) {
                  return ChoiceChip(
                    label: Text(ic.label(isVi)),
                    selected: auth.appIcon == ic,
                    onSelected: (_) =>
                        ref.read(authStateProvider.notifier).setAppIcon(ic),
                  );
                }).toList(),
              ),
              const Divider(height: 28),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.settingsDynamicBackground),
                value: bgEnabled,
                onChanged: (v) =>
                    ref.read(dynamicBgEnabledProvider.notifier).setEnabled(v),
              ),
              SegmentedButton<DynamicBackgroundMode>(
                segments: [
                  ButtonSegment(
                    value: DynamicBackgroundMode.wave,
                    label: Text(l10n.settingsBgDotWave),
                  ),
                  ButtonSegment(
                    value: DynamicBackgroundMode.grid,
                    label: Text(l10n.settingsBgCleanGrid),
                  ),
                ],
                selected: {bgMode},
                onSelectionChanged: (sel) => ref
                    .read(dynamicBackgroundProvider.notifier)
                    .select(sel.first),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSecurity(BuildContext context, bool isVi) {
    final l10n = AppLocalizations.of(context);
    final auth = ref.watch(authStateProvider);
    return MatteContentCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.fingerprintUnlock),
            subtitle: Text(
              isVi
                  ? 'Chỉ dùng Mật khẩu chính & Sinh trắc học — 0% PIN trên di động.'
                  : 'Strictly Master Password & Biometrics — zero PIN on mobile.',
            ),
            value: auth.biometricEnabled,
            onChanged: (v) =>
                ref.read(authStateProvider.notifier).setBiometricEnabled(v),
          ),
          const Divider(height: 24),
          Text(
            isVi ? 'Tự động khóa sau' : 'Auto-Lock Timeout',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: OvSpacing.gutterSm),
          Wrap(
            spacing: OvSpacing.gutterSm,
            children: [1, 5, 15, 30].map((m) {
              return ChoiceChip(
                label: Text('$m min'),
                selected: auth.autoLockMinutes == m,
                onSelected: (_) =>
                    ref.read(authStateProvider.notifier).setAutoLockMinutes(m),
              );
            }).toList(),
          ),
          const SizedBox(height: OvSpacing.gutterLg),
          FilledButton.icon(
            onPressed: () {
              ref.read(authStateProvider.notifier).lockVault();
              context.go('/auth/unlock');
            },
            icon: const Icon(Symbols.lock),
            label: Text(l10n.quickLock),
          ),
        ],
      ),
    );
  }

  Widget _buildAutofill(BuildContext context, bool isVi) {
    final l10n = AppLocalizations.of(context);
    final vault = ref.watch(vaultStateProvider);
    return MatteContentCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.settingsAntiPhishingToggle),
            value: vault.antiPhishingEnabled,
            onChanged: (v) =>
                ref.read(vaultStateProvider.notifier).setAntiPhishingEnabled(v),
          ),
          const Divider(height: 24),
          Text(
            l10n.settingsNeverSaveDomains,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: OvSpacing.gutterSm),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _domainCtrl,
                  decoration: const InputDecoration(hintText: 'example.local'),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: () {
                  ref
                      .read(vaultStateProvider.notifier)
                      .addNeverSaveDomain(_domainCtrl.text);
                  _domainCtrl.clear();
                },
                icon: const Icon(Symbols.add),
              ),
            ],
          ),
          const SizedBox(height: OvSpacing.gutterSm),
          Wrap(
            spacing: OvSpacing.gutterSm,
            children: vault.neverSaveDomains.map((d) {
              return InputChip(
                label: Text(d),
                onDeleted: () => ref
                    .read(vaultStateProvider.notifier)
                    .removeNeverSaveDomain(d),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildBackup(BuildContext context, bool isVi) {
    final l10n = AppLocalizations.of(context);
    return MatteContentCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _backupPwCtrl,
            obscureText: true,
            decoration: InputDecoration(
              labelText: isVi ? 'Mật khẩu mã hóa sao lưu' : 'Backup Encryption Password',
              prefixIcon: const Icon(Symbols.encrypted),
            ),
          ),
          const SizedBox(height: OvSpacing.gutterMd),
          FilledButton.icon(
            onPressed: () {
              final pw = _backupPwCtrl.text.trim();
              if (pw.length < 6) return;
              final jsonPayload = ref
                  .read(vaultStateProvider.notifier)
                  .exportEncryptedBackup(pw);
              setState(() => _exportedBackup = jsonPayload);
            },
            icon: const Icon(Symbols.download),
            label: Text(l10n.settingsExportBackup),
          ),
          if (_exportedBackup != null) ...[
            const SizedBox(height: OvSpacing.gutterMd),
            SelectableText(
              _exportedBackup!,
              maxLines: 6,
              style: OpenVaultTheme.monoStyle(fontSize: 11.5),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDevices(BuildContext context, bool isVi) {
    final devices = ref.watch(vaultStateProvider.select((s) => s.devices));
    return Column(
      children: devices.map((dev) {
        return Padding(
          padding: const EdgeInsets.only(bottom: OvSpacing.gutterSm),
          child: MatteContentCard(
            child: Row(
              children: [
                Icon(
                  dev.isCurrent ? Symbols.smartphone : Symbols.laptop_windows,
                  color: context.ov.primaryContainer,
                ),
                const SizedBox(width: OvSpacing.gutterMd),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        dev.deviceLabel,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      Text(
                        '${dev.lastUsedAt} · ${dev.createdAt}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (!dev.isCurrent)
                  TextButton(
                    onPressed: () => ref
                        .read(vaultStateProvider.notifier)
                        .revokeDevice(dev.id),
                    child: Text(isVi ? 'Thu hồi' : 'Revoke'),
                  ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildSync(BuildContext context, bool isVi) {
    final l10n = AppLocalizations.of(context);
    final vault = ref.watch(vaultStateProvider);
    final auth = ref.watch(authStateProvider);
    return MatteContentCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('${l10n.authServerUrl}: ${auth.serverUrl}'),
          const SizedBox(height: 6),
          Text(
            'Delta Sync Status: ${vault.syncStatus}',
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: context.ov.onSurfaceVariant),
          ),
          const SizedBox(height: OvSpacing.gutterMd),
          OutlinedButton.icon(
            onPressed: () => context.push('/conflicts'),
            icon: const Icon(Symbols.sync_problem),
            label: Text(l10n.vaultConflictTitle),
          ),
        ],
      ),
    );
  }

  Widget _buildRecovery(BuildContext context, bool isVi) {
    final l10n = AppLocalizations.of(context);
    final auth = ref.watch(authStateProvider);
    final code = auth.recoveryKitCode ?? 'OVRK-UNIFIED-KIT-READY';
    return MatteContentCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.authRecoveryKitSavedBody),
          const SizedBox(height: OvSpacing.gutterMd),
          SelectableText(
            code,
            style: OpenVaultTheme.monoStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: context.ov.primaryContainer,
            ),
          ),
          const SizedBox(height: OvSpacing.gutterMd),
          OutlinedButton.icon(
            onPressed: () => Clipboard.setData(ClipboardData(text: code)),
            icon: const Icon(Symbols.content_copy),
            label: Text(l10n.copyCode),
          ),
        ],
      ),
    );
  }

  Widget _buildAbout(BuildContext context, bool isVi) {
    final l10n = AppLocalizations.of(context);
    return MatteContentCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'OpenVault v2.0.0-wave1',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          Text(
            isVi
                ? 'Kiến trúc Zero-Knowledge E2EE với lõi mã hóa Rust (AES-256-CBC+HMAC-SHA256, Argon2id, ES256 Passkeys, OVSF v1, OVBK v1).'
                : 'Zero-Knowledge E2EE architecture powered by Rust core (AES-256-CBC+HMAC-SHA256, Argon2id, ES256 Passkeys, OVSF v1, OVBK v1).',
          ),
          const SizedBox(height: OvSpacing.gutterLg),
          FilledButton.icon(
            onPressed: () async {
              await ref
                  .read(authStateProvider.notifier)
                  .markMobileTourSeen(false);
              if (context.mounted) {
                context.go('/home');
              }
            },
            icon: const Icon(Symbols.play_circle),
            label: Text(l10n.settingsReplayTour),
          ),
        ],
      ),
    );
  }
}
