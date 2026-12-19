import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openvault_app/core/data/vault_repository.dart';

void main() {
  test('Vault+ state seeds no folders, so deleted folders stay deleted', () {
    // Regression: folders used to default to ['Legal & Tax',
    // 'Identity Scans'], so deleting those empty folders only hid
    // them until the next app restart/sign-out reset the state.
    expect(const VaultPlusState().folders, isEmpty);
  });

  test('created folder can be deleted and does not come back', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(vaultPlusStateProvider.notifier);

    expect(notifier.createFolder('Legal & Tax'), 'Legal & Tax');
    expect(container.read(vaultPlusStateProvider).folders, ['Legal & Tax']);

    expect(await notifier.deleteFolder('Legal & Tax'), isTrue);
    expect(container.read(vaultPlusStateProvider).folders, isEmpty);

    // A fresh state (app restart / sign-out) must not resurrect it.
    notifier.clearAll();
    expect(container.read(vaultPlusStateProvider).folders, isEmpty);
  });
}
