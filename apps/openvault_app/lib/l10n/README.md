# Localization (l10n)

`app_vi.arb` is the template (source of truth for keys and `@key` metadata /
placeholders); `app_en.arb` mirrors it. Strings are accessed in code via
`context.l10n.<key>` (see `l10n_ext.dart`).

## Add a language

1. Copy `app_vi.arb` to `app_<code>.arb` (e.g. `app_fr.arb`, `app_ja.arb`).
2. Set `"@@locale": "<code>"` and translate every value. Keep keys, `{placeholder}`
   names and `@key` metadata unchanged.
3. Register the locale: add `Locale('<code>')` to `AppLocalizations.supportedLocales`
   usage / the app locale provider and language picker (search for `supportedLocales`).
4. Regenerate and verify:

   ```sh
   flutter gen-l10n
   flutter analyze
   ```

   `l10n.yaml` at the app root configures generation; generated Dart files live
   next to the ARB files and must not be edited by hand.

## Add a string

Add the key to `app_vi.arb` (plus `@key` placeholder metadata if it takes
arguments), add the same key to every other `app_*.arb`, run `flutter gen-l10n`,
then use `context.l10n.<key>`.
