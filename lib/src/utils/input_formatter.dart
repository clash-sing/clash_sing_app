import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class DigitOnlyFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue,
      TextEditingValue newValue,
      ) {
    // 只保留数字
    final newValueString = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    return TextEditingValue(
      text: newValueString,
      selection: TextSelection.collapsed(offset: newValueString.length),
    );
  }
}
