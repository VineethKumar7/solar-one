import 'box.dart';

/// One wiring picture: parts, wires and steps. The drawing, the 3D model and the step list all come from the same Rig,
/// so they can never show different things.
class RigNode {
  RigNode(this.id, this.kind, this.label, this.isNew, this.step, this.group, this.w, this.plus);
  final String id, kind, label;
  final bool isNew, plus;
  final int step, group; // step = appears here, 0 = already there
  final double w;
  Map<String, Object?> toJson() => {'id': id, 'kind': kind, 'label': label, 'new': isNew, 'step': step, 'group': group, 'w': w, 'plus': plus};
}

class RigWire {
  RigWire(this.a, this.ap, this.b, this.bp, this.color, this.step, this.label);
  final String a, ap, b, bp, color; // color: + red, - black, link = between two panels, cord
  final int step;
  final String? label;
  Map<String, Object?> toJson() => {'a': a, 'ap': ap, 'b': b, 'bp': bp, 'color': color, 'step': step};
}

class RigStep {
  const RigStep(this.title, this.text);
  final String title, text;
}

class Rig {
  Rig(this.chargerName);
  final String chargerName;
  final nodes = <RigNode>[];
  final wires = <RigWire>[];
  final steps = <RigStep>[];
  final need = <String>[], have = <String>[];
  String? note;

  void node(String id, String kind, String label, {bool isNew = false, int step = 0, int group = 0, double w = 0, bool plus = false}) =>
      nodes.add(RigNode(id, kind, label, isNew, step, group, w, plus));
  void wire(String a, String ap, String b, String bp, String color, {int step = 0, String? label}) => wires.add(RigWire(a, ap, b, bp, color, step, label));
  RigNode operator [](String id) => nodes.firstWhere((n) => n.id == id);

  /// The present system: battery +, main fuse, charger fuse, charger. The panel side ends at the solar plug.
  void baseBox(BoxSetup box, Charger c, {required int panelStep, bool battery = true}) {
    node('inlet', 'inlet', 'Solar plug');
    node('charger', 'charger', c.fullName, isNew: c.name != box.charger.name);
    node('cf', 'fuse', c.fuse);
    node('stud', 'stud', box.mainFuseText, isNew: box.mainFuse <= 0);
    wire('inlet', '+out', 'charger', 'pv+', '+', step: panelStep); wire('inlet', '-out', 'charger', 'pv-', '-', step: panelStep);
    wire('charger', 'bat+', 'cf', 'a', '+'); wire('cf', 'b', 'stud', 'out', '+');
    if (battery) { node('bat0', 'battery', box.batteries == 1 ? 'My battery' : 'My ${box.batteries} batteries'); boxBatteryWires(); }
  }

  void boxBatteryWires({int step = 0, int? minusStep}) {
    wire('stud', 'in', 'bat0', '+', '+', step: step);
    wire('charger', 'bat-', 'bat0', '-', '-', step: minusStep ?? step);
  }

  /// All present panels as one, with one + and one −. Nothing is drawn when there is no panel yet.
  void panelToInlet(BoxSetup box, {int step = 0}) {
    if (box.array.isEmpty) return;
    node('panel0', 'panel', box.panels == 1 ? 'My panel' : 'My ${box.panels} panels', w: box.panelW > 550 ? 550 : box.panelW);
    wire('panel0', '+', 'inlet', '+', '+', step: step); wire('panel0', '-', 'inlet', '-', '-', step: step);
  }

  Map<String, Object?> toJson() => {'nodes': [for (final n in nodes) n.toJson()], 'wires': [for (final w in wires) w.toJson()], 'steps': steps.length};
}
