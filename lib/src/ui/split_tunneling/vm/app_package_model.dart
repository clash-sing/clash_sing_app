import 'package:json_annotation/json_annotation.dart';

part 'app_package_model.g.dart';

@JsonSerializable()
class AppPackageModel {
  String name;
  String package;

  AppPackageModel({
    required this.name,
    required this.package,
  });

  factory AppPackageModel.fromJson(Map<String, dynamic> json) => _$AppPackageModelFromJson(json);

  Map<String, dynamic> toJson() => _$AppPackageModelToJson(this);
}