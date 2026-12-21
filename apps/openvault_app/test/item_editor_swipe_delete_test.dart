import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:openvault_app/core/data/vault_item_models.dart';
import 'package:openvault_app/core/data/vault_repository.dart';
import 'package:openvault_app/core/theme/ov_theme.dart';
import 'package:openvault_app/core/widgets/ov_icon.dart';
import 'package:openvault_app/features/items/item_editor_screen.dart';
import 'package:openvault_app/l10n/app_localizations.dart';

void main() {
  testWidgets(
    'editor fields hide row trash icons, preserve header item delete and swipe-to-delete',
    (tester) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer();
      addTearDown(container.dispose);
      container
          .read(vaultStateProvider.notifier)
          .upsertItem(
            const VaultItem(
              id: 'edit-login-swipe-1',
              kind: VaultItemKind.login,
              name: 'GitHub',
              username: 'alice@example.com',
              password: 'S3cure!Password',
              uris: ['https://github.com', 'https://gist.github.com'],
              passkeys: [
                VaultPasskeySummary(
                  credentialId: 'pk-1',
                  rpId: 'github.com',
                  rpName: 'GitHub',
                  userHandle: 'u1',
                  userName: 'alice',
                  keyValue: 'key-1',
                ),
              ],
              customFields: [
                VaultCustomField(name: 'Workspace', value: 'Core'),
              ],
            ),
          );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: OpenVaultTheme.light(),
            locale: const Locale('en'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: const ItemEditorScreen(
              itemId: 'edit-login-swipe-1',
              initialKind: VaultItemKind.login,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Icons render through OvIcon (Twotone), not Material Icon.
      // Symbols.delete and Symbols.delete_outline share code point U+0E92E:
      // only the header move-to-trash button renders an inline red delete icon;
      // the remaining delete icons are the white swipe-reveal panels behind rows.
      final redTrashIcons = find.byWidgetPredicate(
        (w) =>
            w is OvIcon &&
            w.icon == Symbols.delete_outline &&
            w.color != Colors.white,
      );
      expect(redTrashIcons, findsOneWidget);
      final l10n = AppLocalizations.of(
        tester.element(find.byType(ItemEditorScreen)),
      );
      expect(find.byTooltip(l10n.itemMoveToTrash), findsOneWidget);

      final passkeyRow = find.byKey(const ValueKey('field-swipe-passkey-pk-1'));
      final extraUriRow = find.byKey(
        const ValueKey('field-swipe-website-extra-0'),
      );
      expect(passkeyRow, findsOneWidget);
      expect(extraUriRow, findsOneWidget);
      expect(
        find.descendant(of: passkeyRow, matching: redTrashIcons),
        findsNothing,
      );
      expect(
        find.descendant(of: extraUriRow, matching: redTrashIcons),
        findsNothing,
      );
      // Drag handle stays aligned on the field row.
      expect(
        find.descendant(
          of: passkeyRow,
          matching: find.byWidgetPredicate(
            (w) => w is OvIcon && w.icon == Symbols.drag_indicator,
          ),
        ),
        findsOneWidget,
      );

      // Swipe left on Passkey row reveals red delete action and opens confirm dialog.
      await tester.drag(passkeyRow, const Offset(-120, 0));
      await tester.pumpAndSettle();

      final revealDeleteIcon = find.descendant(
        of: passkeyRow,
        matching: find.byWidgetPredicate(
          (w) =>
              w is OvIcon &&
              w.icon == Symbols.delete &&
              w.color == Colors.white,
        ),
      );
      expect(revealDeleteIcon, findsOneWidget);
      await tester.tap(revealDeleteIcon);
      await tester.pumpAndSettle();

      // Confirm deletion removes the Passkey row cleanly.
      final dialogDelete = find.widgetWithText(FilledButton, 'Delete');
      expect(dialogDelete, findsOneWidget);
      await tester.tap(dialogDelete);
      await tester.pumpAndSettle();
      expect(passkeyRow, findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
