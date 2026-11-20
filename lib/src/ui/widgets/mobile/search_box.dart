import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/field_frame.dart';
import 'package:material_ui/material_ui.dart';

/// 搜索框：一颗胶囊，左边放大镜，有字时右边一颗清空键。聚焦是整块一圈的深蓝框。
///
/// 用在列表很长、要按名字找的地方（节点、日志）。只管输入；筛什么由外面决定。
class SearchBox extends StatelessWidget {
  const SearchBox({
    super.key,
    required this.controller,
    required this.hint,
    required this.onChanged,
    this.focusNode,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;
  final FocusNode? focusNode;

  static const double height = 44;
  static const _radius = BorderRadius.all(Radius.circular(height / 2));
  static const _shape = OutlineInputBorder(borderSide: BorderSide.none, borderRadius: _radius);

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    return FieldFrame(
      radius: _radius,
      child: ValueListenableBuilder<TextEditingValue>(
        valueListenable: controller,
        builder: (context, value, _) => TextField(
          controller: controller,
          focusNode: focusNode,
          onChanged: onChanged,
          textInputAction: TextInputAction.search,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: tone.card,
            hintText: hint,
            hintStyle: TextStyle(fontSize: 14, color: tone.mut),
            constraints: const BoxConstraints(minHeight: height, maxHeight: height),
            contentPadding: const EdgeInsets.symmetric(vertical: 12),
            prefixIcon: Icon(CsIcons.search, size: 20, color: tone.mut),
            prefixIconConstraints: const BoxConstraints(minWidth: 44, minHeight: height),
            suffixIcon: value.text.isEmpty
                ? null
                : IconButton(
                    icon: Icon(CsIcons.close, size: 18, color: tone.mut),
                    tooltip: MaterialLocalizations.of(context).deleteButtonTooltip,
                    onPressed: () {
                      controller.clear();
                      onChanged('');
                    },
                  ),
            suffixIconConstraints: const BoxConstraints(minWidth: 44, minHeight: height),
            // 只用来给底色定圆角，不画线
            border: _shape,
            enabledBorder: _shape,
            focusedBorder: _shape,
          ),
        ),
      ),
    );
  }
}
