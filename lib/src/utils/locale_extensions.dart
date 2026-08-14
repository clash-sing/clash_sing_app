import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

extension LocaleExtensions on Locale {
  String getLanguageLabel(BuildContext context) {
    if (languageCode == 'en') {
      return S.of(context).english;
    } else if (languageCode == 'zh' && scriptCode == 'Hant') {
      return S.of(context).traditionalChinese;
    } else if (languageCode == 'zh') {
      return S.of(context).simplifiedChinese;
    } else {
      return toLanguageTag();
    }
  }
}
