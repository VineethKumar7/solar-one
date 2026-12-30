import 'dart:convert';
import 'package:flutter/services.dart';

/// Optional files of the person who builds the app, in assets/private (never part of the public source).
/// my_box.json fills settings that are still empty, model.html is a 3D model of exactly that box.
class PrivateBox {
  const PrivateBox(this.settings, this.model);
  final Map<String, String> settings;
  final bool model;

  static Future<PrivateBox> load() async {
    try {
      final files = (await AssetManifest.loadFromAssetBundle(rootBundle)).listAssets();
      Map<String, String> s = const {};
      if (files.contains('assets/private/my_box.json')) {
        final j = jsonDecode(await rootBundle.loadString('assets/private/my_box.json')) as Map<String, dynamic>;
        s = {for (final e in j.entries) e.key: e.value is String ? e.value as String : jsonEncode(e.value)};
      }
      return PrivateBox(s, files.contains('assets/private/model.html'));
    } catch (_) { return const PrivateBox({}, false); }
  }
}
