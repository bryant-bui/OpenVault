import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/crypto/rust_crypto_bridge.dart';
import '../../core/data/item_avatar_customization.dart';
import '../../core/data/vault_item_models.dart';
import '../../core/data/vault_repository.dart';
import '../../core/theme/ov_theme.dart';
import '../../core/widgets/brand_avatar.dart';
import '../../core/widgets/dot_wave_background.dart';
import '../../core/widgets/syntax_password_text.dart';
import '../../core/widgets/totp_countdown_ring.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/l10n_ext.dart';
import 'item_shared_widgets.dart';
import 'recovery_code_cells.dart';
import '../../core/widgets/ov_animations.dart';
import '../../core/widgets/ov_popup_dialog.dart';
import '../../core/widgets/ov_icon.dart';

Uri? parseLaunchableHttpUri(String raw) {
  final parsed = Uri.tryParse(raw.trim());
  if (parsed == null) return null;
  final scheme = parsed.scheme.toLowerCase();
  if ((scheme != 'http' && scheme != 'https') || parsed.host.isEmpty) {
    return null;
  }
  return parsed;
}

/// Normalized field name for alias matching: lowercase, no diacritics,
/// alphanumeric only. "cardholder name" / "Cardholder_Name" / "Chủ thẻ"
/// all collapse to a comparable token.
String _normFieldName(String raw) {
  const diacritics = {
    'à': 'a',
    'á': 'a',
    'ả': 'a',
    'ã': 'a',
    'ạ': 'a',
    'ă': 'a',
    'ằ': 'a',
    'ắ': 'a',
    'ẳ': 'a',
    'ẵ': 'a',
    'ặ': 'a',
    'â': 'a',
    'ầ': 'a',
    'ấ': 'a',
    'ẩ': 'a',
    'ẫ': 'a',
    'ậ': 'a',
    'è': 'e',
    'é': 'e',
    'ẻ': 'e',
    'ẽ': 'e',
    'ẹ': 'e',
    'ê': 'e',
    'ề': 'e',
    'ế': 'e',
    'ể': 'e',
    'ễ': 'e',
    'ệ': 'e',
    'ì': 'i',
    'í': 'i',
    'ỉ': 'i',
    'ĩ': 'i',
    'ị': 'i',
    'ò': 'o',
    'ó': 'o',
    'ỏ': 'o',
    'õ': 'o',
    'ọ': 'o',
    'ô': 'o',
    'ồ': 'o',
    'ố': 'o',
    'ổ': 'o',
    'ỗ': 'o',
    'ộ': 'o',
    'ơ': 'o',
    'ờ': 'o',
    'ớ': 'o',
    'ở': 'o',
    'ỡ': 'o',
    'ợ': 'o',
    'ù': 'u',
    'ú': 'u',
    'ủ': 'u',
    'ũ': 'u',
    'ụ': 'u',
    'ư': 'u',
    'ừ': 'u',
    'ứ': 'u',
    'ử': 'u',
    'ữ': 'u',
    'ự': 'u',
    'ỳ': 'y',
    'ý': 'y',
    'ỷ': 'y',
    'ỹ': 'y',
    'ỵ': 'y',
    'đ': 'd',
  };
  final buf = StringBuffer();
  for (final ch in raw.trim().toLowerCase().split('')) {
    final c = diacritics[ch] ?? ch;
    if (RegExp(r'[a-z0-9]').hasMatch(c)) buf.write(c);
  }
  return buf.toString();
}

/// Extra raw names (Bitwarden import / legacy / VN) that mean the same
/// thing as a schema key. Display-only: stored data is never rewritten.
const Map<String, List<String>> _schemaAliases = {
  'bank_name': ['bank', 'ngan hang', 'ten ngan hang'],
  'account_number': ['account number', 'so tai khoan', 'stk'],
  'account_holder': [
    'account holder',
    'account holder name',
    'holder name',
    'chu tai khoan',
    'ten chu tai khoan',
    'chu the',
  ],
  'branch': ['chi nhanh'],
  'routing_or_swift': [
    'swift',
    'swift code',
    'routing',
    'routing number',
    'ma swift',
  ],
  'iban': ['so iban'],
  'pin': ['ma pin', 'ma pin giao dich', 'transaction pin'],
  'network': ['chain', 'mang luoi', 'mang luoi chuoi'],
  'token_standard': ['token standard', 'chuan token', 'standard'],
  'wallet_address': ['address', 'wallet address', 'dia chi vi'],
  'seed_phrase': [
    'seed',
    'seed phrase',
    'recovery phrase',
    'mnemonic',
    'cum tu khoi phuc',
    'cum tu bi mat',
  ],
  'private_key': ['private key', 'khoa rieng tu'],
  'passphrase': ['mat khau bo sung'],
  'issuer': ['don vi phat hanh', 'nha phat hanh'],
  'member_id': [
    'member id',
    'membership number',
    'member number',
    'ma hoi vien',
    'ma thanh vien',
    'so the thanh vien',
  ],
  'tier': ['hang the', 'hang thanh vien', 'level'],
  'holder_name': [
    'holder name',
    'cardholder name',
    'name on card',
    'ho ten tren the',
    'ten chu the',
    'chu the',
  ],
  'expiry_date': [
    'expiry',
    'expiry date',
    'expiration',
    'expiration date',
    'exp date',
    'het han',
    'ngay het han',
    'co gia tri den',
  ],
  'barcode_value': ['barcode', 'ma vach', 'gia tri ma vach qr'],
  'barcode_format': ['barcode format', 'dinh dang ma'],
  'passport_number': ['passport number', 'passport no', 'so ho chieu'],
  'full_name': ['full name', 'name', 'ho va ten', 'ho ten'],
  'nationality': ['quoc tich'],
  'date_of_birth': [
    'date of birth',
    'dob',
    'birth date',
    'birthday',
    'ngay sinh',
  ],
  'gender': ['sex', 'gioi tinh'],
  'place_of_birth': ['place of birth', 'noi sinh'],
  'issuing_authority': [
    'issuing authority',
    'issued by',
    'co quan cap',
    'noi cap',
  ],
  'issue_date': ['issue date', 'issued', 'date issued', 'ngay cap'],
  'mrz': ['ma mrz'],
  'id_number': [
    'id number',
    'identity number',
    'so cccd',
    'so dinh danh',
    'so cccd dinh danh',
  ],
  'card_type': ['card type', 'type', 'loai the'],
  'place_of_origin': ['place of origin', 'que quan'],
  'address': ['dia chi', 'noi thuong tru', 'noi cu tru'],
  'license_number': [
    'license number',
    'licence number',
    'so giay phep',
    'so gplx',
  ],
  'license_class': ['license class', 'class', 'hang bang', 'hang gplx'],
  'blood_type': ['blood type', 'nhom mau'],
  'height_weight': ['height weight', 'chieu cao can nang'],
  'allergies': ['allergy', 'di ung'],
  'medications': ['medication', 'thuoc dang dung'],
  'insurance_number': [
    'insurance number',
    'so bhyt',
    'so the bhyt',
    'health insurance number',
  ],
  'physician_name': ['physician', 'doctor', 'bac si dieu tri', 'bac si'],
  'emergency_contact': ['emergency contact', 'lien he khan cap'],
  'license_key': [
    'license key',
    'licence key',
    'serial key',
    'product key',
    'ma ban quyen',
    'khoa ban quyen',
    'ma phan mem',
  ],
  'version': ['phien ban'],
  'registered_email': ['registered email', 'email dang ky'],
  'publisher': ['nha phat hanh'],
  'purchase_date': ['purchase date', 'ngay mua'],
  'renewal_date': [
    'renewal date',
    'expiry date',
    'expiration date',
    'het han gia han',
    'ngay gia han',
  ],
  'key_type': ['key type', 'algorithm', 'thuat toan'],
  'comment': ['nhan', 'nhan comment'],
  'public_key': ['public key'],
  'fingerprint': ['dau van tay', 'dau van tay fingerprint'],
  'provider': ['nha cung cap'],
  'api_key': ['api key', 'client id', 'publishable key', 'api key client id'],
  'api_secret': [
    'api secret',
    'secret key',
    'secret',
    'token',
    'api secret token',
  ],
  'base_url': ['base url', 'endpoint', 'endpoint url', 'url'],
  'scopes': ['scope', 'pham vi quyen', 'pham vi quyen scopes'],
  'environment': ['env', 'moi truong'],
  'hostname': [
    'host',
    'hostname',
    'ip',
    'ip address',
    'dia chi ip',
    'hostname dia chi ip',
  ],
  'port': ['cong', 'cong port'],
  'username': ['user name', 'ten dang nhap', 'user'],
  'password': ['mat khau', 'root pass', 'mat khau root pass'],
  'ssh_key_ref': ['ssh key', 'ssh key lien ket'],
  'os': ['operating system', 'he dieu hanh'],
  'region': ['khu vuc'],
  'ssid': ['wifi name', 'network name', 'ten mang', 'ten mang ssid'],
  'security_type': ['security', 'chuan bao mat', 'security type'],
  'router_ip': ['router ip', 'ip router'],
  'frequency_band': ['frequency', 'band', 'bang tan'],
  'router_admin_password': [
    'router admin password',
    'admin password',
    'mat khau admin router',
  ],
  'hidden_ssid': ['hidden ssid', 'hidden network', 'mang an'],
};

/// Value of a schema field, falling back to a raw alias field when the
/// canonical key is absent (legacy/imported items). The alias row itself
/// is hidden from the custom-fields list, so it renders exactly once,
/// under the VN structured label.
String? _schemaValue(VaultItem item, VaultFieldSpec spec) {
  final exact = item.fieldValue(spec.key);
  if (exact != null && exact.trim().isNotEmpty) return exact;
  final wanted = <String>{
    _normFieldName(spec.key),
    _normFieldName(spec.labelVi),
    _normFieldName(spec.labelEn),
    ...(_schemaAliases[spec.key] ?? const []).map(_normFieldName),
  };
  for (final cf in item.customFields) {
    if (cf.value.trim().isNotEmpty &&
        wanted.contains(_normFieldName(cf.name))) {
      return cf.value;
    }
  }
  return exact;
}

/// First non-empty raw custom field whose name matches [aliases].
String? _aliasValue(VaultItem item, List<String> aliases) {
  final wanted = aliases.map(_normFieldName).toSet();
  for (final cf in item.customFields) {
    if (cf.value.trim().isNotEmpty &&
        wanted.contains(_normFieldName(cf.name))) {
      return cf.value.trim();
    }
  }
  return null;
}

/// Normalized names that duplicate a structured/schema/hero row for this
/// item and must not render again as raw custom fields.
Set<String> _structuredAliasNames(VaultItem item) {
  final names = <String>{
    'notes',
    'note',
    'ghi chu',
    'recovery codes',
    'recoverycodes',
    'mã khôi phục',
    'ma khoi phuc',
    'recovery code',
    'backup codes',
    'name',
    'title',
    'folder',
    'favorite',
    'favourite',
  }.map(_normFieldName).toSet();
  for (final spec in item.kind.schemaFields) {
    names.add(_normFieldName(spec.key));
    names.add(_normFieldName(spec.labelVi));
    names.add(_normFieldName(spec.labelEn));
    names.addAll((_schemaAliases[spec.key] ?? const []).map(_normFieldName));
  }
  switch (item.kind) {
    case VaultItemKind.login:
      names.addAll(
        [
          'username',
          'user name',
          'ten dang nhap',
          'password',
          'mat khau',
          'totp',
          'otp',
          '2fa',
          'one time password',
          'authenticator key',
          'website',
          'websites',
          'url',
          'uri',
          'trang web',
          'passkey',
        ].map(_normFieldName),
      );
    case VaultItemKind.paymentCard:
      // Bitwarden card import dumps these as raw custom fields next to
      // the structured card object (screenshot: cardholder name /
      // number / verification number / type / expiry date).
      names.addAll(
        [
          'cardholder name',
          'card holder name',
          'cardholder',
          'holder name',
          'name on card',
          'chu the',
          'ten chu the',
          'ho ten tren the',
          'number',
          'card number',
          'so the',
          'verification number',
          'verification code',
          'cvv',
          'cvc',
          'code',
          'ma cvv',
          'security code',
          'type',
          'card type',
          'brand',
          'card brand',
          'loai the',
          'thuong hieu',
          'expiry date',
          'expiration date',
          'expiry',
          'expiration',
          'exp month',
          'exp year',
          'expiry month',
          'expiry year',
          'expiration month',
          'expiration year',
          'het han',
          'ngay het han',
          'pin',
          'card pin',
          'ma pin',
          'ma pin the',
        ].map(_normFieldName),
      );
    case VaultItemKind.identity:
      names.addAll(
        [
          'first name',
          'last name',
          'full name',
          'ho va ten',
          'ho ten',
          'email',
          'primary email',
          'email chinh',
          'phone',
          'phone number',
          'so dien thoai',
          'address',
          'dia chi',
          'dia chi giao hang hoa don',
          'country',
          'quoc gia',
          'date of birth',
          'dob',
          'ngay sinh',
          'gender',
          'gioi tinh',
          'company',
          'job title',
          'organization',
        ].map(_normFieldName),
      );
    case VaultItemKind.secureNote:
      names.addAll(
        [
          'content',
          'note content',
          'noi dung',
          'noi dung ma hoa',
          'category',
          'phan loai',
          'classification',
          'protection',
          'bao ve them',
          'security',
        ].map(_normFieldName),
      );
    case VaultItemKind.cryptoWallet:
      names.addAll(['wallet type', 'loai vi'].map(_normFieldName));
    default:
      break;
  }
  return names;
}

/// Genuinely custom fields only: no internal `_ov_*`, no structured
/// aliases, no empty rows, no exact name+value repeats.
List<VaultCustomField> _extraUserFields(VaultItem item) {
  final aliases = _structuredAliasNames(item);
  final seen = <String>{};
  final out = <VaultCustomField>[];
  for (final cf in item.customFields) {
    final norm = _normFieldName(cf.name);
    if (norm.startsWith('ov') &&
        cf.name.trim().toLowerCase().startsWith('_ov')) {
      continue;
    }
    if (aliases.contains(norm)) continue;
    if (cf.value.trim().isEmpty) continue;
    if (!seen.add('$norm=${cf.value.trim()}')) continue;
    out.add(cf);
  }
  return out;
}

VaultFieldSpec _specOf(VaultItem item, String key) =>
    item.kind.schemaFields.where((e) => e.key == key).firstOrNull ??
    VaultFieldSpec(key: key, fieldType: 0, labelVi: key, labelEn: key);

String? _valueOf(VaultItem item, String key) =>
    _schemaValue(item, _specOf(item, key))?.trim();

String? _seedPhrase(VaultItem item) {
  final v = _valueOf(item, 'seed_phrase');
  return (v == null || v.isEmpty) ? null : v;
}

/// Stitch hero subtitle: real issuer/publisher/nationality/etc. when the
/// item carries it, otherwise "`<kind> · <folder>`".
String _heroSubtitle(VaultItem item, String folder, AppLocalizations l10n) {
  String join(List<String?> parts) =>
      parts.where((e) => e != null && e.trim().isNotEmpty).join(' · ');
  final fallback = '${item.kind.labelL10n(l10n)} · $folder';
  return switch (item.kind) {
    VaultItemKind.membershipCard =>
      join([_valueOf(item, 'issuer'), folder]).isEmpty
          ? fallback
          : join([_valueOf(item, 'issuer'), folder]),
    VaultItemKind.softwareLicense =>
      join([_valueOf(item, 'publisher'), _valueOf(item, 'version')]).isEmpty
          ? fallback
          : join([_valueOf(item, 'publisher'), _valueOf(item, 'version')]),
    VaultItemKind.passport =>
      (_valueOf(item, 'nationality') ?? '').isEmpty
          ? fallback
          : join([_valueOf(item, 'nationality'), folder]),
    VaultItemKind.sshKey =>
      join([_valueOf(item, 'key_type'), _valueOf(item, 'comment')]).isEmpty
          ? fallback
          : join([_valueOf(item, 'key_type'), _valueOf(item, 'comment')]),
    VaultItemKind.apiCredential =>
      (_valueOf(item, 'provider') ?? '').isEmpty
          ? fallback
          : join([_valueOf(item, 'provider'), folder]),
    VaultItemKind.wifi =>
      (_valueOf(item, 'frequency_band') ?? '').isEmpty
          ? fallback
          : join([_valueOf(item, 'frequency_band'), folder]),
    VaultItemKind.identity =>
      join([
            _aliasValue(item, ['company', 'organization']),
            _aliasValue(item, ['job title', 'title role']),
          ]).isEmpty
          ? fallback
          : join([
              _aliasValue(item, ['company', 'organization']),
              _aliasValue(item, ['job title', 'title role']),
            ]),
    VaultItemKind.secureNote =>
      (_aliasValue(item, ['category', 'phan loai', 'classification']) ?? '')
              .isEmpty
          ? fallback
          : join([
              _aliasValue(item, ['category', 'phan loai', 'classification']),
              folder,
            ]),
    _ => fallback,
  };
}

/// Stitch hero badge, from real data only. Bank/identity heroes carry no
/// generic badge in Stitch; payment brand falls back to the raw
/// Bitwarden "type" field when the structured brand is empty.
({String label, Color bg, Color fg})? _detailBadge(
  VaultItem item,
  OpenVaultThemeTokens ov,
  AppLocalizations l10n,
) {
  final pill = (
    bg: ov.secondaryContainer.withValues(alpha: 0.75),
    fg: ov.onSecondaryContainer,
  );
  switch (item.kind) {
    case VaultItemKind.bankAccount:
      return null;
    case VaultItemKind.identity:
      return (label: l10n.itemAutofillBadge, bg: pill.bg, fg: pill.fg);
    case VaultItemKind.paymentCard:
      final brand = (item.cardBrand ?? '').trim().isNotEmpty
          ? item.cardBrand!.trim()
          : _aliasValue(item, ['type', 'card type', 'brand', 'card brand']);
      if (brand == null || brand.isEmpty) return null;
      return (label: brand, bg: pill.bg, fg: pill.fg);
    case VaultItemKind.driverLicense:
      final cls = _valueOf(item, 'license_class');
      if (cls != null && cls.isNotEmpty) {
        return (label: l10n.itemLicenseClass(cls), bg: pill.bg, fg: pill.fg);
      }
      return itemStatusBadge(item, ov, l10n);
    case VaultItemKind.softwareLicense:
      final renewal = _valueOf(item, 'renewal_date');
      final dt = renewal == null ? null : DateTime.tryParse(renewal);
      if (dt != null) {
        final active = dt.isAfter(DateTime.now());
        return (
          label: active ? (l10n.itemStatusActive) : (l10n.itemStatusExpired),
          bg: active
              ? ov.surfaceContainerLow
              : ov.errorContainer.withValues(alpha: 0.70),
          fg: active ? ov.success : ov.error,
        );
      }
      return itemStatusBadge(item, ov, l10n);
    case VaultItemKind.secureNote:
      final protection = _aliasValue(item, [
        'protection',
        'bao ve them',
        'security',
      ]);
      if (protection != null && protection.isNotEmpty) {
        return (label: protection, bg: pill.bg, fg: pill.fg);
      }
      return itemStatusBadge(item, ov, l10n);
    case VaultItemKind.login:
      // Stitch 063: only real combos; no badge when neither exists.
      if (!item.hasPasskey && !item.hasTotp) return null;
      return (
        label: item.hasPasskey && item.hasTotp
            ? 'Passkey + 2FA'
            : item.hasPasskey
            ? 'Passkey'
            : '2FA',
        bg: pill.bg,
        fg: pill.fg,
      );
    default:
      return itemStatusBadge(item, ov, l10n);
  }
}

class ItemDetailScreen extends ConsumerStatefulWidget {
  const ItemDetailScreen({super.key, required this.itemId});

  final String itemId;

  @override
  ConsumerState<ItemDetailScreen> createState() => _ItemDetailScreenState();
}

class _ItemDetailScreenState extends ConsumerState<ItemDetailScreen> {
  final Set<String> _revealedKeys = {};
  // Recovery-code used state is persisted encrypted on the item as
  // `_ov_recovery_used` (indexes only, never the codes themselves)
  // and synced in the background via the optimistic save queue.
  final Map<int, int> _recoveryReactivateTaps = {};
  bool _showQrForMembership = false;

  void _toggleReveal(String key) {
    setState(() {
      if (_revealedKeys.contains(key)) {
        _revealedKeys.remove(key);
      } else {
        _revealedKeys.add(key);
      }
    });
  }

  void _copy(String label, String value) {
    if (value.isEmpty) return;
    ref
        .read(clipboardCountdownProvider.notifier)
        .copySensitive(label: label, value: value);
    final l10n = context.l10n;
    final ov = context.ov;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: ov.inverseSurface,
          shape: const StadiumBorder(),
          margin: const EdgeInsets.fromLTRB(
            OvSpacing.pageMargin,
            0,
            OvSpacing.pageMargin,
            OvSpacing.gutterXl,
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: OvSpacing.gutterLg,
            vertical: OvSpacing.gutterSm,
          ),
          content: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              OvIcon(Symbols.check_circle, size: 14, color: ov.success),
              const SizedBox(width: OvSpacing.gutterXs),
              Flexible(
                child: Text(
                  l10n.itemCopiedAutoClear,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall
                      ?.copyWith(color: ov.surfaceContainerLowest),
                ),
              ),
            ],
          ),
        ),
      );
  }

  Future<void> _launchWebsite(String raw) async {
    final uri = parseLaunchableHttpUri(raw);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  /// Empty when no real code can be generated — never a placeholder code.
  String _totpCodeFor(VaultItem item) {
    final secret = item.totp;
    if (secret == null || secret.trim().isEmpty) return '';
    try {
      final res = RustCryptoBridge.instance.generateTotp(
        secret,
        DateTime.now().millisecondsSinceEpoch,
      );
      return (res['code'] ?? '').toString();
    } catch (_) {
      return '';
    }
  }

  /// Grouped display form of a TOTP code (`123 456` / `1234 5678`).
  String _groupedTotpCode(String raw) {
    final clean = raw.replaceAll(RegExp(r'\s+'), '');
    if (clean.length == 6) {
      return '${clean.substring(0, 3)} ${clean.substring(3)}';
    }
    if (clean.length == 8) {
      return '${clean.substring(0, 4)} ${clean.substring(4)}';
    }
    return clean;
  }

  /// 'dd/mm/yyyy · hh:mm', or null when no real date is stored.
  String? _formatDateValue(String? iso) {
    if (iso == null || iso.isEmpty) return null;
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return null;
    final dd = dt.day.toString().padLeft(2, '0');
    final mm = dt.month.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return '$dd/$mm/${dt.year} · $hh:$min';
  }

  String _formatTimestamp(String? iso, AppLocalizations l10n) {
    final value = _formatDateValue(iso);
    if (value == null) {
      return l10n.itemNoUpdateInfo;
    }
    return l10n.itemLastUpdated(value);
  }

  Future<void> _confirmMoveToTrash(
    VaultItem item,
    AppLocalizations l10n,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    final notifier = ref.read(vaultStateProvider.notifier);
    final confirmed = await ovShowDialog<bool>(
      context: context,
      builder: (ctx) => OvPopupDialog(
        icon: Symbols.delete_outline,
        tone: OvPopupTone.destructive,
        title: l10n.itemMoveToTrashTitle,
        message: l10n.itemMoveToTrashBody,
        actions: [
          OvPopupAction.secondary(
            label: l10n.vaultCancel,
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
          OvPopupAction.destructive(
            label: l10n.itemDelete,
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final ok = await notifier.syncSoftDelete(item.id);
    if (!mounted) return;
    if (!ok) {
      messenger.showSnackBar(
        SnackBar(content: Text(ref.read(vaultStateProvider).syncStatus)),
      );
      return;
    }
    if (router.canPop()) {
      router.pop();
    } else {
      router.go('/items');
    }
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(l10n.itemMovedToTrash),
          action: SnackBarAction(
            label: l10n.itemUndo,
            onPressed: () => notifier.syncRestore(item.id),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    final auth = ref.watch(authStateProvider);
    final vault = ref.watch(vaultStateProvider);
    final item = vault.items.where((i) => i.id == widget.itemId).firstOrNull;

    if (item == null) {
      return Scaffold(
        backgroundColor: ov.surface,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(OvSpacing.pageMargin),
                child: Row(
                  children: [
                    ItemGlassCircleButton(
                      icon: Symbols.chevron_left,
                      onTap: () => context.canPop()
                          ? context.pop()
                          : context.go('/items'),
                    ),
                    const SizedBox(width: OvSpacing.gutterMd),
                    Text(l10n.itemDetailTitle, style: textTheme.headlineMedium),
                  ],
                ),
              ),
              Expanded(child: Center(child: Text(l10n.searchNoResults))),
            ],
          ),
        ),
      );
    }

    final folderName = item.folderId != null
        ? vault.folders.where((f) => f.id == item.folderId).firstOrNull?.name
        : null;
    final resolvedFolder = folderName ?? (l10n.itemUnfiled);
    final accountEmail = auth.email.trim();
    final badge = _detailBadge(item, ov, l10n);
    final heroSubtitle = _heroSubtitle(item, resolvedFolder, l10n);
    // Stitch identity strip tint (029/030/032/034): soft gradient of
    // the item's custom avatar color; default items keep the subtle
    // royal-blue default. Recomputed on every build, so changing the
    // avatar color updates the header tint with it.
    final headerTint =
        ItemAvatarCustomization.parse(item.ovIcon).color ?? ov.primaryContainer;

    // Dedupe: raw fields duplicating structured/schema rows (any case /
    // spacing / VN-EN alias, e.g. Bitwarden card import) never render
    // twice; genuinely custom fields still show below the structured rows.
    final extraUserFields = _extraUserFields(item);

    return Scaffold(
      backgroundColor: ov.surface,
      body: DotWaveBackground(
        mode: ref.watch(dynamicBackgroundProvider),
        enabled: ref.watch(dynamicBgEnabledProvider),
        child: SafeArea(
          child: Column(
            children: [
              // Contextual Header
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
                      icon: Symbols.chevron_left,
                      onTap: () => context.canPop()
                          ? context.pop()
                          : context.go('/items'),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          l10n.itemDetailTitle,
                          maxLines: 1,
                          softWrap: false,
                          style: textTheme.headlineMedium?.copyWith(
                            color: ov.onSurface,
                          ),
                        ),
                      ),
                    ),
                    ItemGlassCircleButton(
                      icon: Symbols.star,
                      iconSize: 16,
                      fill: item.favorite ? 1.0 : 0.0,
                      iconColor: ov.primaryContainer,
                      onTap: () async {
                        final ok = await ref
                            .read(vaultStateProvider.notifier)
                            .syncToggleFavorite(item.id);
                        if (!ok && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                ref.read(vaultStateProvider).syncStatus,
                              ),
                            ),
                          );
                        }
                      },
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Tooltip(
                      message: l10n.itemMoveToTrash,
                      child: Semantics(
                        button: true,
                        label: l10n.itemMoveToTrash,
                        child: Material(
                          color: ov.errorContainer.withValues(alpha: 0.75),
                          shape: const CircleBorder(),
                          child: InkWell(
                            onTap: () => _confirmMoveToTrash(item, l10n),
                            customBorder: const CircleBorder(),
                            child: SizedBox(
                              width: 40,
                              height: 40,
                              child: OvIcon(
                                Symbols.delete_outline,
                                size: 18,
                                color: ov.error,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: OvSpacing.gutterSm),
                    Material(
                      color: ov.primaryContainer,
                      shape: const CircleBorder(),
                      child: InkWell(
                        onTap: () => context.push('/items/edit/${item.id}'),
                        customBorder: const CircleBorder(),
                        child: SizedBox(
                          width: 40,
                          height: 40,
                          child: OvIcon(
                            Symbols.edit,
                            size: 16,
                            color: ov.onPrimary,
                          ),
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
                    0,
                    OvSpacing.pageMargin,
                    OvSpacing.gutterXl,
                  ),
                  children: [
                    // Account & Folder Strip (omitted on Login Detail per Stitch)
                    if (item.kind != VaultItemKind.login)
                      ItemAccountFolderStrip(
                        accountEmail: accountEmail,
                        folderLabel: resolvedFolder,
                      ),

                    // Single flat white detail card (Stitch): no grey
                    // outline border, no glass blur/shadow. Only the
                    // identity header strip carries a light tint.
                    Container(
                      decoration: BoxDecoration(
                        color: ov.surfaceContainerLowest,
                        borderRadius: BorderRadius.circular(OvRadius.xl),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(OvRadius.xl),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Identity Header Strip: light gradient tint
                            // of the avatar color (Stitch 135deg,
                            // alpha 0.14 -> 0.04), clipped to the card's
                            // top corners by the ClipRRect above.
                            Container(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    headerTint.withValues(alpha: 0.14),
                                    headerTint.withValues(alpha: 0.04),
                                  ],
                                ),
                              ),
                              padding: const EdgeInsets.all(OvSpacing.gutterLg),
                              child: Row(
                                children: [
                                  BrandAvatar(
                                    title: item.name,
                                    customIconBase64: item.ovIcon,
                                    domain: item.primaryDomain,
                                    fallbackIcon: item.kind.icon,
                                    size: 48,
                                  ),
                                  const SizedBox(width: OvSpacing.gutterMd),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: textTheme.headlineMedium
                                              ?.copyWith(color: ov.onSurface),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          heroSubtitle,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: textTheme.bodySmall?.copyWith(
                                            color: ov.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (badge != null) ...[
                                    const SizedBox(width: OvSpacing.gutterMd),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: OvSpacing.gutterSm,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: badge.bg,
                                        borderRadius: BorderRadius.circular(
                                          OvRadius.full,
                                        ),
                                      ),
                                      child: Text(
                                        badge.label,
                                        maxLines: 1,
                                        softWrap: false,
                                        style: textTheme.labelSmall?.copyWith(
                                          color: badge.fg,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),

                            // Kind-Specific Unified Rows
                            ..._buildKindRows(item, ov, l10n, textTheme),

                            // Extra User Custom Fields
                            for (final cf in extraUserFields) ...[
                              _detailDivider(ov),
                              _buildCustomFieldRow(cf, item.kind, ov, l10n),
                            ],

                            // Recovery codes live in their own card below
                            // (Stitch 063), not inside this card.
                            if (item.kind == VaultItemKind.cryptoWallet &&
                                (_seedPhrase(item)?.isNotEmpty ?? false)) ...[
                              _detailDivider(ov),
                              _buildSeedPhraseCard(
                                _seedPhrase(item)!,
                                ov,
                                l10n,
                                textTheme,
                              ),
                            ],
                            if (item.kind == VaultItemKind.membershipCard &&
                                (((_schemaValue(
                                              item,
                                              _specOf(item, 'barcode_value'),
                                            ) ??
                                            '')
                                        .trim()
                                        .isNotEmpty) ||
                                    ((_schemaValue(
                                              item,
                                              _specOf(item, 'member_id'),
                                            ) ??
                                            '')
                                        .trim()
                                        .isNotEmpty))) ...[
                              _detailDivider(ov),
                              _buildMembershipBarcodeCard(
                                item,
                                ov,
                                l10n,
                                textTheme,
                              ),
                            ],
                            if (item.kind == VaultItemKind.wifi &&
                                ((_schemaValue(item, _specOf(item, 'ssid')) ??
                                        '')
                                    .trim()
                                    .isNotEmpty)) ...[
                              _detailDivider(ov),
                              _buildWifiQrCard(item, ov, l10n, textTheme),
                            ],
                          ],
                        ),
                      ),
                    ),

                    // Notes: plain on the app background below the
                    // main white card, readable wrapping, no card.
                    if ((item.notes ?? '').trim().isNotEmpty ||
                        item.kind == VaultItemKind.secureNote) ...[
                      const SizedBox(height: OvSpacing.gutterLg),
                      _buildPlainNotes(item, ov, l10n, textTheme),
                    ],

                    // Recovery Codes: separate card (Stitch 063).
                    if (item.kind == VaultItemKind.login &&
                        _extractRecoveryCodes(item).isNotEmpty) ...[
                      const SizedBox(height: OvSpacing.gutterMd),
                      Container(
                        decoration: BoxDecoration(
                          color: ov.surfaceContainerLowest,
                          borderRadius: BorderRadius.circular(OvRadius.xl),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(OvRadius.xl),
                          child: _buildRecoveryCodesCard(
                            item,
                            _extractRecoveryCodes(item),
                            ov,
                            l10n,
                            textTheme,
                          ),
                        ),
                      ),
                    ],

                    const SizedBox(height: OvSpacing.gutterXs),
                  ],
                ),
              ),
              // Metadata dates pinned centered near the bottom edge,
              // outside the scroll view so notes/content never
              // overlap them.
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  OvSpacing.pageMargin,
                  OvSpacing.gutterSm,
                  OvSpacing.pageMargin,
                  OvSpacing.gutterMd,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        OvIcon(
                          Symbols.history,
                          size: 14,
                          color: ov.onSurfaceVariant,
                        ),
                        const SizedBox(width: OvSpacing.gutterXs),
                        Flexible(
                          child: Text(
                            _formatTimestamp(item.revisionDate, l10n),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: textTheme.bodySmall?.copyWith(
                              color: ov.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (item.kind == VaultItemKind.login &&
                        _formatDateValue(
                              item.rawEncryptedJson?['creationDate']
                                  ?.toString(),
                            ) !=
                            null) ...[
                      const SizedBox(height: OvSpacing.gutterXs),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          OvIcon(
                            Symbols.calendar_today,
                            size: 14,
                            color: ov.onSurfaceVariant,
                          ),
                          const SizedBox(width: OvSpacing.gutterXs),
                          Flexible(
                            child: Text(
                              '${l10n.itemCreated}: '
                              '${_formatDateValue(item.rawEncryptedJson?['creationDate']?.toString())}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: textTheme.bodySmall?.copyWith(
                                color: ov.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _secureNoteBody(VaultItem item) => (item.notes ?? '').trim().isNotEmpty
      ? item.notes!
      : (_aliasValue(item, [
              'content',
              'note content',
              'noi dung',
              'noi dung ma hoa',
            ]) ??
            '');

  Widget _buildPlainNotes(
    VaultItem item,
    OpenVaultThemeTokens ov,
    AppLocalizations l10n,
    TextTheme textTheme,
  ) {
    final isSecureNote = item.kind == VaultItemKind.secureNote;
    final body = isSecureNote ? _secureNoteBody(item) : item.notes!.trim();
    final revealed = _revealedKeys.contains('secure_note_body');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: OvSpacing.gutterXs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  isSecureNote
                      ? l10n.itemEncryptedContent
                      : l10n.vaultPlusFilterNotes,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelSmall?.copyWith(
                    color: ov.onSurfaceVariant,
                  ),
                ),
              ),
              if (isSecureNote) ...[
                InkWell(
                  onTap: () => _toggleReveal('secure_note_body'),
                  borderRadius: BorderRadius.circular(OvRadius.full),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: OvSpacing.gutterSm,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: ov.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(OvRadius.full),
                    ),
                    child: Text(
                      revealed ? l10n.itemHideContent : l10n.itemRevealContent,
                      style: textTheme.labelSmall?.copyWith(color: ov.primary),
                    ),
                  ),
                ),
                const SizedBox(width: OvSpacing.gutterXs),
                _detailIconButton(
                  icon: Symbols.content_copy,
                  color: ov.primary,
                  onTap: () => _copy(l10n.itemNoteContent, body),
                ),
              ],
            ],
          ),
          const SizedBox(height: OvSpacing.gutterXs),
          SelectableText(
            isSecureNote && !revealed
                ? '••••••••••••••••••••••••'
                : (body.isEmpty ? '—' : body),
            style: isSecureNote
                ? OpenVaultTheme.monoStyle(fontSize: 13, color: ov.onSurface)
                : textTheme.bodyMedium?.copyWith(
                    color: ov.onSurface,
                    height: 1.45,
                  ),
          ),
        ],
      ),
    );
  }

  Widget _detailDivider(OpenVaultThemeTokens ov) => itemHairlineDivider(ov);

  List<Widget> _buildKindRows(
    VaultItem item,
    OpenVaultThemeTokens ov,
    AppLocalizations l10n,
    TextTheme textTheme,
  ) {
    switch (item.kind) {
      case VaultItemKind.login:
        final username = (item.username ?? '').trim().isNotEmpty
            ? item.username!.trim()
            : (_aliasValue(item, ['username', 'user name', 'ten dang nhap']) ??
                  '');
        final pw = (item.password ?? '').isNotEmpty
            ? item.password!
            : (_aliasValue(item, ['password', 'mat khau']) ?? '');
        final uris = item.uris.isNotEmpty
            ? item.uris
            : [
                ?_aliasValue(item, ['website', 'url', 'uri', 'trang web']),
              ];
        return [
          if (username.isNotEmpty) ...[
            _detailDivider(ov),
            _DetailFieldRow(
              label: l10n.itemUsername,
              value: username,
              onCopy: () => _copy(l10n.itemUsername, username),
            ),
          ],
          if (pw.isNotEmpty) ...[
            _detailDivider(ov),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                OvSpacing.gutterLg,
                OvSpacing.gutterSm,
                OvSpacing.gutterSm,
                OvSpacing.gutterSm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.itemPassword,
                    style: textTheme.labelSmall?.copyWith(
                      color: ov.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Expanded(
                        child: SyntaxColoredPasswordText(
                          password: pw,
                          revealed: _revealedKeys.contains('password'),
                          fontSize: 15,
                          maxLines: 1,
                        ),
                      ),
                      SizedBox(
                        width: 72,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            _detailIconButton(
                              icon: _revealedKeys.contains('password')
                                  ? Symbols.visibility_off
                                  : Symbols.visibility,
                              color: ov.onSurfaceVariant,
                              onTap: () => _toggleReveal('password'),
                            ),
                            _detailIconButton(
                              icon: Symbols.content_copy,
                              color: ov.primary,
                              onTap: () => _copy(l10n.itemPassword, pw),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          if (item.hasTotp) ...[
            _detailDivider(ov),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                OvSpacing.gutterLg,
                OvSpacing.gutterSm,
                OvSpacing.gutterSm,
                OvSpacing.gutterSm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.itemTotpLabel,
                    style: textTheme.labelSmall?.copyWith(
                      color: ov.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (_totpCodeFor(item).isEmpty)
                    Text(
                      l10n.itemTotpGenerateFailed,
                      style: textTheme.bodySmall?.copyWith(color: ov.error),
                    )
                  else
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(OvRadius.md),
                            onTap: () => _copy('2FA', _totpCodeFor(item)),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  _groupedTotpCode(_totpCodeFor(item)),
                                  maxLines: 1,
                                  softWrap: false,
                                  style: OpenVaultTheme.monoStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w600,
                                    color: ov.onSurface,
                                  ).copyWith(letterSpacing: 0.5),
                                ),
                              ),
                            ),
                          ),
                        ),
                        // Same 72-wide right icon column as the rows
                        // below: cap-height countdown ring in the left
                        // icon slot, copy action in the right slot.
                        SizedBox(
                          width: 72,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              SizedBox(
                                width: 36,
                                child: Center(
                                  child: TotpCountdownRing(
                                    code: _totpCodeFor(item),
                                    layout: TotpRingLayout.ringOnly,
                                    // Digit cap-height at 22px mono.
                                    ringSize: 16,
                                    showCopyIcon: false,
                                    onRefresh: () => setState(() {}),
                                    onCopied: () =>
                                        _copy('2FA', _totpCodeFor(item)),
                                  ),
                                ),
                              ),
                              _detailIconButton(
                                icon: Symbols.content_copy,
                                color: ov.primary,
                                onTap: () => _copy('2FA', _totpCodeFor(item)),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ],
          for (final pk in item.passkeys) ...[
            _detailDivider(ov),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                OvSpacing.gutterLg,
                OvSpacing.gutterSm,
                OvSpacing.gutterSm,
                OvSpacing.gutterSm,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Passkey',
                          style: textTheme.labelSmall?.copyWith(
                            color: ov.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${pk.rpId} · ${pk.userName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleMedium?.copyWith(
                            color: ov.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    width: 72,
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: SizedBox(
                        width: 36,
                        child: OvIcon(
                          Symbols.passkey,
                          size: 16,
                          color: ov.primary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          for (final uri in uris) ...[
            _detailDivider(ov),
            if (uri.trim().toLowerCase().startsWith('androidapp://'))
              // Linked Android app for autofill: show the package
              // name plainly instead of a raw androidapp:// URI
              // mislabeled as a website.
              _DetailFieldRow(
                label: l10n.itemAndroidApp,
                value: uri
                    .trim()
                    .substring('androidapp://'.length)
                    .split('/')
                    .first,
                monospace: true,
                onCopy: () => _copy(
                  l10n.itemAndroidApp,
                  uri.trim().substring('androidapp://'.length).split('/').first,
                ),
              )
            else
              _DetailFieldRow(
                label: l10n.itemWebsite,
                value: uri,
                monospace: true,
                onCopy: () => _copy('URL', uri),
                onOpenExternal: parseLaunchableHttpUri(uri) != null
                    ? () => _launchWebsite(uri)
                    : null,
              ),
          ],
        ];

      case VaultItemKind.paymentCard:
        // Structured card object wins; raw Bitwarden-import aliases only
        // fill gaps, and are hidden as custom rows either way.
        final holder = (item.cardHolderName ?? '').trim().isNotEmpty
            ? item.cardHolderName!.trim()
            : (_aliasValue(item, [
                    'cardholder name',
                    'card holder name',
                    'cardholder',
                    'holder name',
                    'name on card',
                    'chu the',
                  ]) ??
                  '');
        final num = (item.cardNumber ?? '').trim().isNotEmpty
            ? item.cardNumber!.trim()
            : (_aliasValue(item, ['number', 'card number', 'so the']) ?? '');
        final digits = num.replaceAll(RegExp(r'[^0-9]'), '');
        final maskedCard = digits.length >= 8
            ? '${digits.substring(0, 4)} •••• •••• ${digits.substring(digits.length - 4)}'
            : num;
        final exp = (item.cardExpMonth ?? '').trim().isNotEmpty
            ? '${item.cardExpMonth} / ${item.cardExpYear ?? ''}'
            : (_aliasValue(item, [
                    'expiry date',
                    'expiration date',
                    'expiry',
                    'het han',
                  ]) ??
                  '');
        final cvv = (item.cardCode ?? '').trim().isNotEmpty
            ? item.cardCode!.trim()
            : (_aliasValue(item, [
                    'verification number',
                    'verification code',
                    'cvv',
                    'cvc',
                    'security code',
                    'ma cvv',
                  ]) ??
                  '');
        final pin = (item.fieldValue('_ov_pin') ?? '').trim().isNotEmpty
            ? item.fieldValue('_ov_pin')!.trim()
            : (_aliasValue(item, ['pin', 'card pin', 'ma pin the']) ?? '');
        return [
          if (holder.isNotEmpty) ...[
            _detailDivider(ov),
            _DetailFieldRow(
              label: l10n.itemCardholder,
              value: holder,
              onCopy: () => _copy(l10n.itemCardholder, holder),
            ),
          ],
          if (num.isNotEmpty) ...[
            _detailDivider(ov),
            _DetailFieldRow(
              label: l10n.itemCardNumber,
              value: _revealedKeys.contains('cardNumber') ? num : maskedCard,
              monospace: true,
              revealed: _revealedKeys.contains('cardNumber'),
              onReveal: () => _toggleReveal('cardNumber'),
              onCopy: () => _copy(l10n.itemCardNumber, num),
            ),
          ],
          if (exp.isNotEmpty) ...[
            _detailDivider(ov),
            _DetailFieldRow(
              label: l10n.itemCardExpiry,
              value: exp,
              monospace: true,
              onCopy: () => _copy(l10n.itemCardExpiry, exp),
            ),
          ],
          if (cvv.isNotEmpty) ...[
            _detailDivider(ov),
            _DetailFieldRow(
              label: l10n.itemCardCvv,
              value: _revealedKeys.contains('cvv') ? cvv : '•••',
              monospace: true,
              revealed: _revealedKeys.contains('cvv'),
              onReveal: () => _toggleReveal('cvv'),
              onCopy: () => _copy('CVV', cvv),
            ),
          ],
          if (pin.isNotEmpty) ...[
            _detailDivider(ov),
            _DetailFieldRow(
              label: l10n.itemCardPin,
              value: _revealedKeys.contains('_ov_pin') ? pin : '••••',
              monospace: true,
              revealed: _revealedKeys.contains('_ov_pin'),
              onReveal: () => _toggleReveal('_ov_pin'),
              onCopy: () => _copy('PIN', pin),
            ),
          ],
        ];

      case VaultItemKind.identity:
        final structuredName =
            '${item.identityFirstName ?? ''} ${item.identityLastName ?? ''}'
                .trim();
        final fullName = structuredName.isNotEmpty
            ? structuredName
            : (_aliasValue(item, ['full name', 'ho va ten', 'ho ten']) ?? '');
        final email = (item.identityEmail ?? '').trim().isNotEmpty
            ? item.identityEmail!.trim()
            : (_aliasValue(item, ['email', 'primary email', 'email chinh']) ??
                  '');
        final phone = (item.identityPhone ?? '').trim().isNotEmpty
            ? item.identityPhone!.trim()
            : (_aliasValue(item, ['phone', 'phone number', 'so dien thoai']) ??
                  '');
        final dob =
            _aliasValue(item, ['date of birth', 'dob', 'ngay sinh']) ?? '';
        final gender = _aliasValue(item, ['gender', 'gioi tinh']) ?? '';
        final address = (item.identityAddress ?? '').trim().isNotEmpty
            ? item.identityAddress!.trim()
            : (_aliasValue(item, ['address', 'dia chi']) ?? '');
        final country = (item.identityCountry ?? '').trim().isNotEmpty
            ? item.identityCountry!.trim()
            : (_aliasValue(item, ['country', 'quoc gia']) ?? '');
        return [
          if (fullName.isNotEmpty) ...[
            _detailDivider(ov),
            _DetailFieldRow(
              label: l10n.itemFullName,
              value: fullName,
              onCopy: () => _copy(l10n.itemFullName, fullName),
            ),
          ],
          if (email.isNotEmpty) ...[
            _detailDivider(ov),
            _DetailFieldRow(
              label: l10n.itemPrimaryEmail,
              value: email,
              onCopy: () => _copy('Email', email),
            ),
          ],
          if (phone.isNotEmpty) ...[
            _detailDivider(ov),
            _DetailFieldRow(
              label: l10n.itemPhone,
              value: phone,
              monospace: true,
              onCopy: () => _copy(l10n.itemPhone, phone),
            ),
          ],
          if (dob.isNotEmpty) ...[
            _detailDivider(ov),
            _DetailFieldRow(
              label: l10n.itemDateOfBirth,
              value: dob,
              monospace: true,
              onCopy: () => _copy(l10n.itemDateOfBirth, dob),
            ),
          ],
          if (gender.isNotEmpty) ...[
            _detailDivider(ov),
            _DetailFieldRow(label: l10n.itemGender, value: gender),
          ],
          if (address.isNotEmpty) ...[
            _detailDivider(ov),
            _DetailFieldRow(
              label: l10n.itemAddressLabel,
              value: address,
              onCopy: () => _copy(l10n.itemAddress, address),
            ),
          ],
          if (country.isNotEmpty) ...[
            _detailDivider(ov),
            _DetailFieldRow(label: l10n.itemCountry, value: country),
          ],
        ];

      case VaultItemKind.secureNote:
        final category = _aliasValue(item, [
          'category',
          'phan loai',
          'classification',
        ]);
        final protection = _aliasValue(item, [
          'protection',
          'bao ve them',
          'security',
        ]);
        return [
          if (category != null && category.isNotEmpty) ...[
            _detailDivider(ov),
            _DetailFieldRow(label: l10n.itemCategory, value: category),
          ],
          if (protection != null && protection.isNotEmpty) ...[
            _detailDivider(ov),
            _DetailFieldRow(label: l10n.itemExtraProtection, value: protection),
          ],
        ];

      case VaultItemKind.server:
        final host = _valueOf(item, 'hostname') ?? '';
        final user = _valueOf(item, 'username') ?? '';
        final port = _valueOf(item, 'port') ?? '22';
        final quickSsh = (host.isNotEmpty && user.isNotEmpty)
            ? 'ssh $user@$host${port.isNotEmpty && port != '22' ? ' -p $port' : ''}'
            : host;
        return [
          if (quickSsh.isNotEmpty) ...[
            _detailDivider(ov),
            _DetailFieldRow(
              label: l10n.itemQuickConnectCommand,
              value: quickSsh,
              monospace: true,
              onCopy: () => _copy('SSH', quickSsh),
            ),
          ],
          ..._buildSchemaRows(item, ov, l10n, excludeKeys: const {}),
        ];

      case VaultItemKind.cryptoWallet:
        final rows = _buildSchemaRows(
          item,
          ov,
          l10n,
          excludeKeys: const {'seed_phrase'},
        );
        final walletType = _aliasValue(item, ['wallet type', 'loai vi']);
        if (walletType != null && walletType.isNotEmpty) {
          // Stitch 032: Mạng lưới, Loại ví, Địa chỉ ví, Private Key.
          final at = rows.length >= 2 ? 2 : rows.length;
          rows.insertAll(at, [
            _detailDivider(ov),
            _DetailFieldRow(label: l10n.itemWalletType, value: walletType),
          ]);
        }
        return rows;

      case VaultItemKind.membershipCard:
        return _buildSchemaRows(
          item,
          ov,
          l10n,
          excludeKeys: const {'_ov_card_brand_color', 'barcode_format'},
        );

      default:
        return _buildSchemaRows(item, ov, l10n, excludeKeys: const {});
    }
  }

  /// Stitch row order per kind (029/030/032/034/063/071-076/082-086).
  /// Keys not listed keep schema order after the listed ones.
  static const Map<VaultItemKind, List<String>> _stitchOrder = {
    VaultItemKind.bankAccount: [
      'bank_name',
      'account_holder',
      'account_number',
      'branch',
      'routing_or_swift',
      'iban',
      'pin',
    ],
    VaultItemKind.cryptoWallet: [
      'network',
      'wallet_address',
      'private_key',
      'passphrase',
    ],
    VaultItemKind.membershipCard: [
      'member_id',
      'holder_name',
      'expiry_date',
      'barcode_value',
    ],
    VaultItemKind.passport: [
      'passport_number',
      'full_name',
      'date_of_birth',
      'gender',
      'place_of_birth',
      'issue_date',
      'expiry_date',
      'issuing_authority',
      'mrz',
    ],
    VaultItemKind.idCard: [
      'id_number',
      'full_name',
      'date_of_birth',
      'gender',
      'place_of_origin',
      'address',
      'issue_date',
      'expiry_date',
      'issuing_authority',
    ],
    VaultItemKind.driverLicense: [
      'license_number',
      'full_name',
      'date_of_birth',
      'nationality',
      'address',
      'issue_date',
      'expiry_date',
      'issuing_authority',
    ],
    VaultItemKind.medicalRecord: [
      'insurance_number',
      'height_weight',
      'allergies',
      'medications',
      'emergency_contact',
      'physician_name',
    ],
    VaultItemKind.softwareLicense: [
      'license_key',
      'registered_email',
      'purchase_date',
      'renewal_date',
    ],
    VaultItemKind.sshKey: [
      'fingerprint',
      'public_key',
      'private_key',
      'passphrase',
    ],
    VaultItemKind.apiCredential: [
      'api_key',
      'api_secret',
      'base_url',
      'scopes',
      'expiry_date',
    ],
    VaultItemKind.server: [
      'hostname',
      'username',
      'password',
      'os',
      'region',
      'ssh_key_ref',
    ],
    VaultItemKind.wifi: [
      'ssid',
      'password',
      'router_ip',
      'security_type',
      'router_admin_password',
      'hidden_ssid',
    ],
  };

  /// Stitch VN labels where they differ from the shared schema labels
  /// (editor keeps its own labels; detail matches Stitch).
  static const Map<String, String> _stitchLabelVi = {
    'bank_name': 'Ngân hàng',
    'account_holder': 'Chủ tài khoản',
    'routing_or_swift': 'Mã SWIFT',
    'pin': 'Mã PIN giao dịch',
    'network': 'Mạng lưới',
    'private_key': 'Private Key',
    'member_id': 'Mã hội viên',
    'holder_name': 'Họ tên trên thẻ',
    'expiry_date': 'Hết hạn',
    'passport_number': 'Số hộ chiếu',
    'issuing_authority': 'Cơ quan cấp',
    'id_number': 'Số CCCD / ID',
    'expiry_date_id': 'Có giá trị đến',
    'license_number': 'Số GPLX',
    'insurance_number': 'Số thẻ BHYT',
    'physician_name': 'Bác sĩ / Cơ sở khám',
    'license_key': 'Mã bản quyền (License Key)',
    'renewal_date': 'Hết hạn gia hạn',
    'fingerprint': 'Fingerprint (SHA256)',
    'api_key': 'Publishable Key',
    'api_secret': 'Secret Key',
    'base_url': 'Endpoint URL',
    'hostname': 'Địa chỉ IP',
    'username': 'Username',
    'password_server': 'Mật khẩu / Root Pass',
    'password_wifi': 'Mật khẩu Wi-Fi',
    'router_ip': 'IP Router',
    'ssid': 'Tên mạng (SSID)',
  };

  String _detailLabel(VaultItem item, VaultFieldSpec spec, bool isVi) {
    if (!isVi) return spec.labelEn;
    if (spec.key == 'expiry_date' &&
        (item.kind == VaultItemKind.idCard ||
            item.kind == VaultItemKind.driverLicense ||
            item.kind == VaultItemKind.passport)) {
      return item.kind == VaultItemKind.passport
          ? 'Ngày hết hạn'
          : 'Có giá trị đến';
    }
    if (spec.key == 'password') {
      return item.kind == VaultItemKind.wifi
          ? _stitchLabelVi['password_wifi']!
          : _stitchLabelVi['password_server']!;
    }
    if (spec.key == 'issuing_authority' &&
        item.kind == VaultItemKind.driverLicense) {
      return 'Nơi cấp';
    }
    return _stitchLabelVi[spec.key] ?? spec.labelVi;
  }

  /// Schema keys already shown in the hero subtitle/badge for this item;
  /// rendering them again as rows would duplicate (Stitch omits them).
  Set<String> _heroShownKeys(VaultItem item) {
    bool has(String k) => (_valueOf(item, k) ?? '').isNotEmpty;
    return switch (item.kind) {
      VaultItemKind.membershipCard => {
        if (has('issuer')) 'issuer',
        if (has('tier')) 'tier',
        // Barcode card below shows the value; row would duplicate it.
        if (has('barcode_value') || has('member_id')) 'barcode_value',
      },
      VaultItemKind.cryptoWallet => {
        if (has('token_standard')) 'token_standard',
      },
      VaultItemKind.passport => {if (has('nationality')) 'nationality'},
      VaultItemKind.idCard => {if (has('card_type')) 'card_type'},
      VaultItemKind.driverLicense => {
        if (has('license_class')) 'license_class',
      },
      VaultItemKind.medicalRecord => {if (has('blood_type')) 'blood_type'},
      VaultItemKind.softwareLicense => {
        if (has('publisher')) 'publisher',
        if (has('version')) 'version',
      },
      VaultItemKind.sshKey => {
        if (has('key_type')) 'key_type',
        if (has('comment')) 'comment',
      },
      VaultItemKind.apiCredential => {
        if (has('provider')) 'provider',
        if (has('environment')) 'environment',
      },
      VaultItemKind.server => {if (has('port')) 'port'},
      VaultItemKind.wifi => {
        if (has('frequency_band')) 'frequency_band',
        // QR card below encodes the SSID; Stitch has no SSID row.
        if (has('ssid')) 'ssid',
      },
      _ => const <String>{},
    };
  }

  List<Widget> _buildSchemaRows(
    VaultItem item,
    OpenVaultThemeTokens ov,
    AppLocalizations l10n, {
    required Set<String> excludeKeys,
  }) {
    final hidden = {...excludeKeys, ..._heroShownKeys(item)};
    final specs = item.kind.schemaFields
        .where(
          (sp) =>
              !hidden.contains(sp.key) &&
              !sp.key.startsWith('_ov_') &&
              ((_schemaValue(item, sp) ?? '').trim().isNotEmpty),
        )
        .toList();
    final order = _stitchOrder[item.kind] ?? const <String>[];
    specs.sort((a, b) {
      final ia = order.indexOf(a.key);
      final ib = order.indexOf(b.key);
      if (ia == -1 && ib == -1) return 0;
      if (ia == -1) return 1;
      if (ib == -1) return -1;
      return ia.compareTo(ib);
    });
    return [
      for (final spec in specs) ...[
        _detailDivider(ov),
        _buildSchemaSpecRow(spec, item, ov, l10n),
      ],
    ];
  }

  Widget _buildSchemaSpecRow(
    VaultFieldSpec spec,
    VaultItem item,
    OpenVaultThemeTokens ov,
    AppLocalizations l10n,
  ) {
    final isVi = l10n.localeName == 'vi';
    final raw = (_schemaValue(item, spec) ?? '').trim();
    // Stitch shows document/account numbers and the license key in
    // plain text with copy only; true secrets keep eye + masking.
    const plainInStitch = {
      'account_number',
      'passport_number',
      'id_number',
      'license_number',
      'insurance_number',
      'license_key',
      'api_key',
    };
    final isSecret = spec.isSecret && !plainInStitch.contains(spec.key);
    final revealed = _revealedKeys.contains(spec.key);
    final label = _detailLabel(item, spec, isVi);
    final displayValue = spec.isBoolean
        ? (raw == 'true' ? (l10n.itemYes) : (l10n.itemNo))
        : (isSecret && !revealed ? '••••••••••••••••' : raw);

    return _DetailFieldRow(
      label: label,
      value: displayValue,
      monospace: spec.monospace || plainInStitch.contains(spec.key),
      revealed: revealed,
      onReveal: isSecret ? () => _toggleReveal(spec.key) : null,
      onCopy: spec.copyable && raw.isNotEmpty ? () => _copy(label, raw) : null,
    );
  }

  Widget _buildCustomFieldRow(
    VaultCustomField cf,
    VaultItemKind kind,
    OpenVaultThemeTokens ov,
    AppLocalizations l10n,
  ) {
    final isVi = l10n.localeName == 'vi';
    final norm = _normFieldName(cf.name);
    final secretName = [
      'password',
      'matkhau',
      'pin',
      'secret',
      'privatekey',
      'seed',
      'cvv',
      'token',
      'passphrase',
    ].any(norm.contains);
    final isSecret = cf.type == 1 || secretName;
    final revealed = _revealedKeys.contains('extra_${cf.name}');
    // Known EN custom names get a VN label; unknown names stay as typed.
    const vnLabels = {
      'category': 'Phân loại',
      'wallet type': 'Loại ví',
      'loai vi': 'Loại ví',
      'company': 'Công ty',
      'job title': 'Chức vụ',
    };
    final label = isVi
        ? (vnLabels[cf.name.trim().toLowerCase()] ?? cf.name)
        : cf.name;
    return _DetailFieldRow(
      label: label,
      value: isSecret && !revealed ? '••••••••••••' : cf.value,
      monospace: isSecret,
      revealed: revealed,
      onReveal: isSecret ? () => _toggleReveal('extra_${cf.name}') : null,
      onCopy: () => _copy(label, cf.value),
    );
  }

  String _recoveryCodesRaw(VaultItem item) =>
      _aliasValue(item, ['recovery codes', 'mã khôi phục']) ??
      item.fieldValue('recovery_codes') ??
      item.fieldValue('_ov_recovery_codes') ??
      '';

  List<RecoveryCodeCell> _extractRecoveryCodes(VaultItem item) =>
      parseRecoveryCodeCells(_recoveryCodesRaw(item));

  Set<int> _usedRecoveryIndexes(VaultItem item, int count) {
    return parseRecoveryUsedIndexes(
      item.fieldValue('_ov_recovery_used') ?? '',
      cellCount: count,
      legacyCellCount: legacyRecoveryCellCount(_recoveryCodesRaw(item)),
    );
  }

  void _persistRecoveryUsed(VaultItem item, Set<int> used) {
    final fields = [
      for (final cf in item.customFields)
        if (cf.name != '_ov_recovery_used') cf,
      if (used.isNotEmpty)
        VaultCustomField(
          name: '_ov_recovery_used',
          value: encodeRecoveryUsedIndexes(used),
          type: 1,
        ),
    ];
    ref
        .read(vaultStateProvider.notifier)
        .saveItemOptimistic(item.copyWith(customFields: fields));
  }

  Widget _buildRecoveryCodesCard(
    VaultItem item,
    List<RecoveryCodeCell> codes,
    OpenVaultThemeTokens ov,
    AppLocalizations l10n,
    TextTheme textTheme,
  ) {
    final used = _usedRecoveryIndexes(item, codes.length);
    final remaining = codes.length - used.length;
    final revealed = _revealedKeys.contains('recovery_codes');
    return Column(
      children: [
        // Tinted header band behind the title row.
        Container(
          decoration: BoxDecoration(
            color: ov.warningSoft,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(OvRadius.xl),
            ),
          ),
          padding: const EdgeInsets.fromLTRB(
            OvSpacing.gutterLg,
            OvSpacing.gutterSm,
            OvSpacing.gutterSm,
            OvSpacing.gutterSm,
          ),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: ov.warning.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(OvRadius.md),
                ),
                child: OvIcon(Symbols.key, size: 16, color: ov.warning),
              ),
              const SizedBox(width: OvSpacing.gutterSm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.itemRecoveryCodes,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleMedium,
                    ),
                    Text(
                      l10n.itemRecoveryCodesActive(remaining, codes.length),
                      style: textTheme.bodySmall?.copyWith(
                        color: ov.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: revealed
                    ? l10n.itemHideContent
                    : l10n.itemRevealContent,
                icon: OvIcon(
                  revealed ? Symbols.visibility_off : Symbols.visibility,
                  size: 20,
                  color: ov.onSurfaceVariant,
                ),
                onPressed: () => _toggleReveal('recovery_codes'),
              ),
            ],
          ),
        ),
        _detailDivider(ov),
        Column(
          children: [
            for (int r = 0; r < codes.length; r += 2)
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _buildRecoveryCodeCell(
                        item: item,
                        index: r,
                        code: codes[r],
                        used: used,
                        revealed: revealed,
                        ov: ov,
                        l10n: l10n,
                        hasRightBorder: true,
                      ),
                    ),
                    Expanded(
                      child: r + 1 < codes.length
                          ? _buildRecoveryCodeCell(
                              item: item,
                              index: r + 1,
                              code: codes[r + 1],
                              used: used,
                              revealed: revealed,
                              ov: ov,
                              l10n: l10n,
                              hasRightBorder: false,
                            )
                          : const SizedBox(),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildRecoveryCodeCell({
    required VaultItem item,
    required int index,
    required RecoveryCodeCell code,
    required Set<int> used,
    required bool revealed,
    required OpenVaultThemeTokens ov,
    required AppLocalizations l10n,
    required bool hasRightBorder,
  }) {
    final isUsed = used.contains(index);
    return InkWell(
      onTap: () {
        if (!isUsed) {
          // Tap copies this exact code, then marks it used.
          _recoveryReactivateTaps.clear();
          _copy(l10n.itemRecoveryCodes, code.copyValue);
          _persistRecoveryUsed(item, {...used, index});
          return;
        }
        // Used cells are inert except: 5 taps reactivates.
        final taps = (_recoveryReactivateTaps[index] ?? 0) + 1;
        _recoveryReactivateTaps
          ..clear()
          ..[index] = taps;
        if (taps >= 5) {
          _recoveryReactivateTaps.clear();
          _persistRecoveryUsed(item, {...used}..remove(index));
          ovHapticSelection();
        }
      },
      child: Opacity(
        opacity: isUsed ? 0.45 : 1,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: OvSpacing.gutterLg,
            vertical: OvSpacing.gutterSm,
          ),
          decoration: BoxDecoration(
            border: Border(
              right: hasRightBorder
                  ? BorderSide(color: ov.outlineVariant.withValues(alpha: 0.30))
                  : BorderSide.none,
              bottom: BorderSide(
                color: ov.outlineVariant.withValues(alpha: 0.30),
              ),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                (index + 1).toString().padLeft(2, '0'),
                style: OpenVaultTheme.monoStyle(
                  fontSize: 11,
                  color: ov.onSurfaceVariant,
                ),
              ),
              Text(
                revealed ? code.display : '•••• ••••',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style:
                    OpenVaultTheme.monoStyle(
                      fontSize: 13,
                      color: isUsed ? ov.onSurfaceVariant : ov.onSurface,
                    ).copyWith(
                      decoration: isUsed ? TextDecoration.lineThrough : null,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSeedPhraseCard(
    String phrase,
    OpenVaultThemeTokens ov,
    AppLocalizations l10n,
    TextTheme textTheme,
  ) {
    final words = phrase
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList(growable: false);
    final revealed = _revealedKeys.contains('seed_phrase');
    // Inside the flat detail card: no nested glass/border/gradient.
    return Padding(
      padding: const EdgeInsets.all(OvSpacing.gutterLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: ov.warning.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(OvRadius.md),
                ),
                child: OvIcon(Symbols.key, size: 16, color: ov.warning),
              ),
              const SizedBox(width: OvSpacing.gutterSm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.itemRecoveryPhrase,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleMedium,
                    ),
                    Text(
                      l10n.itemSeedWordCount(words.length),
                      style: textTheme.bodySmall?.copyWith(
                        color: ov.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              _detailIconButton(
                icon: revealed ? Symbols.visibility_off : Symbols.visibility,
                color: ov.onSurfaceVariant,
                background: ov.surfaceContainerLow,
                onTap: () => _toggleReveal('seed_phrase'),
              ),
              _detailIconButton(
                icon: Symbols.content_copy,
                color: ov.primary,
                background: ov.surfaceContainerLow,
                onTap: () => _copy(l10n.itemSeedPhrase, phrase),
              ),
            ],
          ),
          const SizedBox(height: OvSpacing.gutterMd),
          Column(
            children: [
              for (int r = 0; r < words.length; r += 3) ...[
                if (r > 0) const SizedBox(height: OvSpacing.gutterSm),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (int c = 0; c < 3; c++) ...[
                        if (c > 0) const SizedBox(width: OvSpacing.gutterSm),
                        Expanded(
                          child: r + c < words.length
                              ? Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: OvSpacing.gutterSm,
                                    vertical: OvSpacing.gutterXs,
                                  ),
                                  decoration: BoxDecoration(
                                    color: ov.surfaceContainerLow,
                                    borderRadius: BorderRadius.circular(
                                      OvRadius.md,
                                    ),
                                  ),
                                  child: Text(
                                    '${r + c + 1}. ${revealed ? words[r + c] : '•••••'}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: OpenVaultTheme.monoStyle(
                                      fontSize: 12,
                                      color: ov.onSurface,
                                    ),
                                  ),
                                )
                              : const SizedBox(),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMembershipBarcodeCard(
    VaultItem item,
    OpenVaultThemeTokens ov,
    AppLocalizations l10n,
    TextTheme textTheme,
  ) {
    final codeVal = (_valueOf(item, 'barcode_value') ?? '').isNotEmpty
        ? _valueOf(item, 'barcode_value')!
        : (_valueOf(item, 'member_id') ?? '');
    final format = _valueOf(item, 'barcode_format') ?? '';
    // Inside the flat detail card: no nested glass/border/gradient.
    return Padding(
      padding: const EdgeInsets.all(OvSpacing.gutterLg),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: ov.secondaryContainer.withValues(alpha: 0.60),
                  borderRadius: BorderRadius.circular(OvRadius.md),
                ),
                child: OvIcon(Symbols.barcode, size: 16, color: ov.primary),
              ),
              const SizedBox(width: OvSpacing.gutterSm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.itemBarcodeFastScan,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleMedium,
                    ),
                    Text(
                      l10n.itemBarcodePresentAtScanner,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: ov.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: OvSpacing.gutterSm),
              InkWell(
                onTap: () => setState(
                  () => _showQrForMembership = !_showQrForMembership,
                ),
                borderRadius: BorderRadius.circular(OvRadius.full),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: OvSpacing.gutterSm,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: ov.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(OvRadius.full),
                  ),
                  child: Text(
                    _showQrForMembership
                        ? (format.isEmpty ? 'Barcode' : format)
                        : 'QR',
                    style: OpenVaultTheme.monoStyle(
                      fontSize: 12,
                      color: ov.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: OvSpacing.gutterLg),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(OvSpacing.gutterLg),
            decoration: BoxDecoration(
              color: ov.surfaceContainerLow,
              borderRadius: BorderRadius.circular(OvRadius.lg),
            ),
            child: Column(
              children: [
                if (_showQrForMembership)
                  QrImageView(
                    data: codeVal,
                    size: 148,
                    backgroundColor: ov.surfaceContainerLowest,
                  )
                else
                  _BarcodeVisualStrip(value: codeVal, color: ov.onSurface),
                const SizedBox(height: OvSpacing.gutterSm),
                Text(
                  codeVal,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: OpenVaultTheme.monoStyle(
                    fontSize: 13,
                    color: ov.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWifiQrCard(
    VaultItem item,
    OpenVaultThemeTokens ov,
    AppLocalizations l10n,
    TextTheme textTheme,
  ) {
    final ssid = _valueOf(item, 'ssid') ?? '';
    final pass = _valueOf(item, 'password') ?? '';
    final secField = _valueOf(item, 'security_type') ?? '';
    final sec = secField.isNotEmpty
        ? secField
        : (pass.isEmpty ? 'nopass' : 'WPA');
    // Inside the flat detail card: no nested glass/border/gradient.
    return Padding(
      padding: const EdgeInsets.all(OvSpacing.gutterLg),
      child: Column(
        children: [
          Text(l10n.vaultWifiQrTitle, style: textTheme.titleMedium),
          const SizedBox(height: 2),
          Text(
            l10n.itemWifiQrScanHint(ssid),
            textAlign: TextAlign.center,
            style: textTheme.bodySmall?.copyWith(color: ov.onSurfaceVariant),
          ),
          const SizedBox(height: OvSpacing.gutterMd),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: ov.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(OvRadius.md),
            ),
            child: QrImageView(
              data: 'WIFI:T:$sec;S:$ssid;P:$pass;;',
              size: 164,
              backgroundColor: ov.surfaceContainerLowest,
            ),
          ),
        ],
      ),
    );
  }
}

/// Stitch trailing detail action: p8 circle, icon 16.
Widget _detailIconButton({
  required IconData icon,
  required VoidCallback onTap,
  required Color color,
  String? tooltip,
  Color? background,
}) {
  return IconButton(
    onPressed: onTap,
    tooltip: tooltip,
    iconSize: 16,
    padding: const EdgeInsets.all(10),
    constraints: const BoxConstraints.tightFor(width: 36, height: 36),
    style: IconButton.styleFrom(
      backgroundColor: background,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      minimumSize: const Size(36, 36),
      fixedSize: const Size(36, 36),
      visualDensity: VisualDensity.compact,
    ),
    icon: OvIcon(icon, color: color),
  );
}

class _DetailFieldRow extends StatelessWidget {
  const _DetailFieldRow({
    required this.label,
    required this.value,
    this.monospace = false,
    this.revealed = false,
    this.onReveal,
    this.onCopy,
    this.onOpenExternal,
  });

  final String label;
  final String value;
  final bool monospace;
  final bool revealed;
  final VoidCallback? onReveal;
  final VoidCallback? onCopy;
  final VoidCallback? onOpenExternal;

  @override
  Widget build(BuildContext context) {
    final ov = context.ov;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        OvSpacing.gutterLg,
        OvSpacing.gutterSm,
        OvSpacing.gutterSm,
        OvSpacing.gutterSm,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall
                      ?.copyWith(color: ov.onSurfaceVariant),
                ),
                const SizedBox(height: 1),
                // Every detail field value stays on one line: long
                // values (issuing bank, website URL, ...) truncate
                // with an ellipsis instead of wrapping. The copy /
                // reveal / open actions beside it are unchanged.
                Text(
                  value.isEmpty ? '—' : value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: monospace
                      ? OpenVaultTheme.monoStyle(
                          fontSize: 13,
                          color: ov.onSurface,
                        )
                      : Theme.of(context).textTheme.titleMedium
                            ?.copyWith(color: ov.onSurface),
                ),
              ],
            ),
          ),
          if (onReveal != null ||
              (onCopy != null && value.isNotEmpty) ||
              onOpenExternal != null)
            SizedBox(
              // Fixed right-side action column: copy icons line up
              // across rows whether or not a reveal icon is present.
              width:
                  onReveal != null &&
                      onCopy != null &&
                      value.isNotEmpty &&
                      onOpenExternal != null
                  ? 108
                  : 72,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (onReveal != null)
                    _detailIconButton(
                      icon: revealed
                          ? Symbols.visibility_off
                          : Symbols.visibility,
                      color: ov.onSurfaceVariant,
                      onTap: onReveal!,
                    ),
                  if (onCopy != null && value.isNotEmpty)
                    _detailIconButton(
                      icon: Symbols.content_copy,
                      color: ov.primary,
                      onTap: onCopy!,
                    ),
                  if (onOpenExternal != null)
                    _detailIconButton(
                      icon: Symbols.open_in_new,
                      color: ov.primary,
                      onTap: onOpenExternal!,
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _BarcodeVisualStrip extends StatelessWidget {
  const _BarcodeVisualStrip({required this.value, required this.color});

  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final units = <int>[];
    for (final codeUnit in value.codeUnits) {
      units.add((codeUnit % 3) + 1);
      units.add(((codeUnit >> 2) % 2) + 1);
      units.add(((codeUnit >> 4) % 3) + 1);
    }
    if (units.isEmpty) {
      units.addAll([2, 1, 3, 1, 2, 2, 1, 3]);
    }
    return SizedBox(
      height: 44,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (int i = 0; i < units.length && i < 48; i++)
              Container(
                width: units[i].toDouble() * 1.4,
                height: 44,
                margin: EdgeInsets.only(right: (i % 3 == 0) ? 2.5 : 1.5),
                color: color,
              ),
          ],
        ),
      ),
    );
  }
}
