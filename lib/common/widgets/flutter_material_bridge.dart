// Intentional bridge for third-party widgets still using package:flutter/material.dart.
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as fm
    show Material, MaterialType, Theme, ThemeData;
import 'package:material_ui/material_ui.dart';

/// Bridges apps using `package:material_ui` to third-party widgets built
/// against `package:flutter/material.dart` (such as `any_link_preview`,
/// `table_calendar`, and `flutter_map`).
///
/// Because `package:material_ui` and `package:flutter/material.dart` define
/// separate [Material] classes, widgets using Flutter's [InkWell] or
/// [IconButton] throw `Null check operator used on a null value` inside
/// `Material.of(context)` unless wrapped in a `flutter/material` [Material]
/// ancestor.
class FlutterMaterialBridge extends StatelessWidget {
  final Widget child;

  const FlutterMaterialBridge({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final platform = Theme.of(context).platform;
    final brightness = Theme.of(context).brightness;
    final bridgedTheme = brightness == Brightness.light
        ? fm.ThemeData.light().copyWith(platform: platform)
        : fm.ThemeData.dark().copyWith(platform: platform);

    return fm.Theme(
      data: bridgedTheme,
      child: fm.Material(
        type: fm.MaterialType.transparency,
        child: child,
      ),
    );
  }
}
