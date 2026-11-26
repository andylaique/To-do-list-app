import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'notifier.dart';

class Ev {
  final String id;
  final int n;
  String title, notes, status;
  DateTime start;
  DateTime? doneAt;
  int postponed;
  Ev({required this.id, required this.n, required this.title, required this.start, this.notes = '',
      this.status = 'pending', this.doneAt, this.postponed = 0});

  Map<String, dynamic> toJson() => {'id': id, 'n': n, 'title': title, 'notes': notes, 'status': status,
        'start': start.millisecondsSinceEpoch, 'doneAt': doneAt?.millisecondsSinceEpoch, 'postponed': postponed};
  factory Ev.fromJson(Map<String, dynamic> j) => Ev(id: j['id'], n: j['n'], title: j['title'], notes: j['notes'] ?? '',
      status: j['status'], start: DateTime.fromMillisecondsSinceEpoch(j['start']),
      doneAt: j['doneAt'] == null ? null : DateTime.fromMillisecondsSinceEpoch(j['doneAt']), postponed: j['postponed'] ?? 0);
}

class Store extends ChangeNotifier {
  final SharedPreferences _p;
  List<Ev> events;
  int _counter;
  Store._(this._p, this.events, this._counter);

  static Future<Store> load() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString('events');
    final list = raw == null ? <Ev>[] : (jsonDecode(raw) as List).map((e) => Ev.fromJson(e)).toList();
    return Store._(p, list, p.getInt('counter') ?? 1);
  }

  Future<void> _save() async {
    await _p.setString('events', jsonEncode(events.map((e) => e.toJson()).toList()));
    await _p.setInt('counter', _counter);
    notifyListeners();
  }

  List<Ev> get pending => events.where((e) => e.status == 'pending').toList()..sort((a, b) => a.start.compareTo(b.start));
  List<Ev> get history => events.where((e) => e.status == 'done').toList()..sort((a, b) => b.doneAt!.compareTo(a.doneAt!));

  Future<void> add(String title, DateTime start, {String notes = ''}) async {
    final e = Ev(id: DateTime.now().microsecondsSinceEpoch.toString(), n: _counter++, title: title, start: start, notes: notes);
    events.add(e);
    await _save();
    await Notifier.schedule(e);
  }

  Future<void> done(Ev e) async {
    e.status = 'done';
    e.doneAt = DateTime.now();
    await _save();
    await Notifier.cancel(e);
  }

  Future<void> postpone(Ev e, DateTime to) async {
    e.start = to;
    e.postponed++;
    await _save();
    await Notifier.schedule(e);
  }

  Future<void> remove(Ev e) async {
    events.remove(e);
    await _save();
    await Notifier.cancel(e);
  }
}
