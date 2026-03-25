import 'package:json_annotation/json_annotation.dart';

part 'app_package_model.g.dart';

@JsonSerializable()
class AppPackageModel {
  /// 应用名称
  String appName;
  /// 包名
  String packageName;
  /// 首次安装时间（单位：毫秒）
  int firstInstallTime;
  /// 是否系统应用
  bool isSystemApp;

  AppPackageModel({
    required this.appName,
    required this.packageName,
    required this.firstInstallTime,
    required this.isSystemApp,
  });

  factory AppPackageModel.fromJson(Map<String, dynamic> json) => _$AppPackageModelFromJson(json);

  Map<String, dynamic> toJson() => _$AppPackageModelToJson(this);
}