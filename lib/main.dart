import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:table_calendar/table_calendar.dart';
import 'notifier.dart';
import 'parser.dart';
import 'store.dart';

const teal = Color(0xFF0F766E);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Notifier.init();
  runApp(ZetaApp(store: await Store.load()));
}

class ZetaApp extends StatelessWidget {
  final Store store;
  const ZetaApp({super.key, required this.store});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Zeta',
        theme: ThemeData(colorSchemeSeed: teal, useMaterial3: true, scaffoldBackgroundColor: const Color(0xFFFBFAF7)),
        home: Home(store: store),
      );
}

class Home extends StatefulWidget {
  final Store store;
  const Home({super.key, required this.store});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int tab = 0;
  @override
  Widget build(BuildContext context) {
    final pages = [CalendarPage(store: widget.store), AddPage(store: widget.store, onSaved: () => setState(() => tab = 0)), HistoryPage(store: widget.store)];
    return Scaffold(
      appBar: AppBar(title: const Text('Zeta', style: TextStyle(fontWeight: FontWeight.bold)), backgroundColor: Colors.transparent),
      body: pages[tab],
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.calendar_month), label: 'Calendar'),
          NavigationDestination(icon: Icon(Icons.add_circle_outline), label: 'Add'),
          NavigationDestination(icon: Icon(Icons.emoji_events_outlined), label: 'History'),
        ],
      ),
    );
  }
}

// ---------------- Calendar ----------------
class CalendarPage extends StatefulWidget {
  final Store store;
  const CalendarPage({super.key, required this.store});
  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  DateTime focused = DateTime.now();
  DateTime? selected;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) {
          final pending = widget.store.pending;
          final shown = selected == null
              ? pending
              : pending.where((e) => isSameDay(e.start, selected)).toList();
          return Column(children: [
            TableCalendar<Ev>(
              firstDay: DateTime(2020), lastDay: DateTime(2100), focusedDay: focused,
              startingDayOfWeek: StartingDayOfWeek.monday,
              selectedDayPredicate: (d) => selected != null && isSameDay(d, selected),
              eventLoader: (d) => pending.where((e) => isSameDay(e.start, d)).toList(),
              onDaySelected: (s, f) => setState(() { selected = isSameDay(s, selected) ? null : s; focused = f; }),
              onPageChanged: (f) => focused = f,
              headerStyle: const HeaderStyle(formatButtonVisible: false, titleCentered: true),
              calendarStyle: const CalendarStyle(
                  todayDecoration: BoxDecoration(color: Color(0x330F766E), shape: BoxShape.circle),
                  selectedDecoration: BoxDecoration(color: teal, shape: BoxShape.circle),
                  markerDecoration: BoxDecoration(color: Color(0xFFE11D48), shape: BoxShape.circle)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Align(alignment: Alignment.centerLeft,
                  child: Text(selected == null ? 'UPCOMING & OVERDUE' : DateFormat.yMMMEd().format(selected!),
                      style: Theme.of(context).textTheme.labelMedium)),
            ),
            Expanded(
              child: shown.isEmpty
                  ? const Center(child: Text('Nothing here yet. Tap Add.'))
                  : ListView(children: [for (final e in shown) EventTile(store: widget.store, ev: e)]),
            ),
          ]);
        },
      );
}

class EventTile extends StatelessWidget {
  final Store store;
  final Ev ev;
  const EventTile({super.key, required this.store, required this.ev});

  @override
  Widget build(BuildContext context) {
    final late = ev.start.isBefore(DateTime.now());
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(ev.title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
          Text(DateFormat('EEE, MMM d · HH:mm').format(ev.start) + (ev.postponed > 0 ? ' · postponed ${ev.postponed}×' : ''),
              style: TextStyle(color: late ? Colors.red : Colors.black54)),
          const SizedBox(height: 8),
          Row(children: [
            FilledButton(onPressed: () => store.done(ev), child: const Text('Done ✓')),
            const SizedBox(width: 8),
            OutlinedButton(onPressed: () => _postpone(context), child: const Text('Postpone')),
            const Spacer(),
            IconButton(onPressed: () => store.remove(ev), icon: const Icon(Icons.delete_outline)),
          ]),
        ]),
      ),
    );
  }

  void _postpone(BuildContext context) {
    final now = DateTime.now();
    var tonight = DateTime(now.year, now.month, now.day, 20);
    if (tonight.isBefore(now)) tonight = now.add(const Duration(hours: 1));
    showModalBottomSheet(
      context: context,
      builder: (_) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(title: const Text('In 1 hour'), onTap: () { store.postpone(ev, now.add(const Duration(hours: 1))); Navigator.pop(context); }),
          ListTile(title: const Text('This evening (20:00)'), onTap: () { store.postpone(ev, tonight); Navigator.pop(context); }),
          ListTile(title: const Text('Tomorrow, same time'), onTap: () { store.postpone(ev, ev.start.add(const Duration(days: 1))); Navigator.pop(context); }),
        ]),
      ),
    );
  }
}

// ---------------- Add ----------------
class AddPage extends StatefulWidget {
  final Store store;
  final VoidCallback onSaved;
  const AddPage({super.key, required this.store, required this.onSaved});
  @override
  State<AddPage> createState() => _AddPageState();
}

class _AddPageState extends State<AddPage> {
  final paste = TextEditingController(), title = TextEditingController(), notes = TextEditingController();
  List<Candidate> cands = [];
  DateTime when = DateTime.now().add(const Duration(hours: 1));
  String msg = 'Paste a message, email or page text and Zeta will find the date and time.';

  void read() {
    final c = parseText(paste.text);
    setState(() {
      cands = c;
      if (c.isNotEmpty) {
        when = c.first.start;
        msg = 'Found ${c.length} date(s). Check and save.';
        if (title.text.isEmpty) {
          title.text = paste.text.trim().split('\n').firstWhere((l) => l.trim().length > 3, orElse: () => '').trim();
          if (title.text.length > 80) title.text = title.text.substring(0, 80);
        }
      } else {
        msg = 'No date found. Fill it in manually below.';
      }
    });
  }

  Future<void> pick() async {
    final d = await showDatePicker(context: context, initialDate: when, firstDate: DateTime(2020), lastDate: DateTime(2100));
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(when));
    if (t == null) return;
    setState(() => when = DateTime(d.year, d.month, d.day, t.hour, t.minute));
  }

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
        Text(msg, style: const TextStyle(color: Colors.black54)),
        const SizedBox(height: 8),
        TextField(controller: paste, minLines: 3, maxLines: 6, decoration: const InputDecoration(border: OutlineInputBorder(), hintText: 'Paste text here')),
        Row(children: [
          TextButton.icon(
              onPressed: () async { final d = await Clipboard.getData('text/plain'); if (d?.text != null) { paste.text = d!.text!; read(); } },
              icon: const Icon(Icons.paste), label: const Text('Paste')),
          const Spacer(),
          FilledButton.icon(onPressed: read, icon: const Icon(Icons.auto_awesome), label: const Text('Read it')),
        ]),
        if (cands.isNotEmpty)
          Wrap(spacing: 8, children: [
            for (final c in cands)
              ChoiceChip(
                label: Text(DateFormat('EEE d MMM, HH:mm').format(c.start) + (c.hasTime ? '' : ' (no time)')),
                selected: c.start == when,
                onSelected: (_) => setState(() => when = c.start),
              ),
          ]),
        const Divider(height: 32),
        TextField(controller: title, decoration: const InputDecoration(labelText: 'Activity', border: OutlineInputBorder())),
        const SizedBox(height: 12),
        ListTile(
          shape: RoundedRectangleBorder(side: const BorderSide(color: Colors.black26), borderRadius: BorderRadius.circular(4)),
          leading: const Icon(Icons.event), title: Text(DateFormat('EEE, MMM d y · HH:mm').format(when)), onTap: pick),
        const SizedBox(height: 12),
        TextField(controller: notes, decoration: const InputDecoration(labelText: 'Notes (optional)', border: OutlineInputBorder())),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () async {
            if (title.text.trim().isEmpty) { setState(() => msg = 'Add an activity name first.'); return; }
            await widget.store.add(title.text.trim(), when, notes: notes.text);
            paste.clear(); title.clear(); notes.clear(); cands = [];
            widget.onSaved();
          },
          child: const Text('Add to Zeta')),
      ]);
}

// ---------------- History ----------------
class HistoryPage extends StatelessWidget {
  final Store store;
  const HistoryPage({super.key, required this.store});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final h = store.history;
          return ListView(children: [
            Padding(padding: const EdgeInsets.all(16), child: Text('${h.length} goal(s) attained', style: Theme.of(context).textTheme.titleMedium)),
            for (final e in h)
              ListTile(leading: const Icon(Icons.check_circle, color: teal), title: Text(e.title),
                  subtitle: Text('Done ${DateFormat('MMM d, HH:mm').format(e.doneAt!)}')),
          ]);
        },
      );
}
