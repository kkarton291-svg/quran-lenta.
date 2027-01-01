import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

const gold = Color(0xFFEDD6A8);
const backs = [Color(0xFF05231B), Color(0xFF0D1B2A), Color(0xFF000000), Color(0xFF241A2E)];
const moods = {
  'Терпение': ['2:153', '2:155', '3:200', '39:10', '94:5'],
  'Надежда': ['39:53', '12:87', '65:3', '94:6', '2:286'],
  'Благодарность': ['14:7', '2:152', '31:12', '16:18', '55:13'],
};

late SharedPreferences prefs;
final app = ValueNotifier(0);
final player = AudioPlayer();
final playing = ValueNotifier<String?>(null);
final cache = <String, List>{};
final rnd = Random();

String get lang => prefs.getString('lang') ?? 'ru';
double get size => prefs.getDouble('size') ?? 19;
Color get back => backs[prefs.getInt('back') ?? 0];
List<String> get saved => prefs.getStringList('saved') ?? [];

void toggle(String id) {
  final s = saved;
  s.contains(id) ? s.remove(id) : s.add(id);
  prefs.setStringList('saved', s);
  app.value++;
}

Future<List> sura(String l, int n) async {
  final key = '${l}_$n';
  if (cache[key] != null) return cache[key]!;
  final dir = await getApplicationDocumentsDirectory();
  final file = File('${dir.path}/$key.json');
  if (await file.exists()) {
    return cache[key] = jsonDecode(await file.readAsString());
  }
  final name = l == 'ru' ? 'russian_aboadel' : 'kyrgyz_hakimov';
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final req = await client.getUrl(
        Uri.parse('https://quranenc.com/api/v1/translation/sura/$name/$n'));
    final res = await req.close();
    if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
    final list =
        jsonDecode(await res.transform(utf8.decoder).join())['result'] as List;
    await file.writeAsString(jsonEncode(list));
    return cache[key] = list;
  } finally {
    client.close();
  }
}

Future<void> listen(String id) async {
  if (playing.value == id) {
    await player.stop();
    playing.value = null;
    return;
  }
  final p = id.split(':').map((e) => e.padLeft(3, '0')).join();
  playing.value = id;
  try {
    await player
        .play(UrlSource('https://everyayah.com/data/Alafasy_128kbps/$p.mp3'));
  } catch (_) {
    playing.value = null;
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  prefs = await SharedPreferences.getInstance();
  player.onPlayerComplete.listen((_) => playing.value = null);
  runApp(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
              seedColor: gold, brightness: Brightness.dark)),
      home: const Home()));
}

class Ayah extends StatefulWidget {
  const Ayah(this.s, this.r, {super.key, this.n, this.title, this.pages});
  final int s;
  final int? n;
  final double r;
  final String? title;
  final PageController? pages;
  @override
  State<Ayah> createState() => _AyahState();
}

class _AyahState extends State<Ayah> {
  late Future<List> data = sura(lang, widget.s);
  bool turning = false;

  // Долистали длинный аят до края: переходим дальше
  bool edge(OverscrollNotification e) {
    final pages = widget.pages;
    if (pages == null || turning || e.dragDetails == null) return false;
    if (e.overscroll.abs() < 2) return false;
    turning = true;
    const d = Duration(milliseconds: 300);
    (e.overscroll > 0
            ? pages.nextPage(duration: d, curve: Curves.easeOut)
            : pages.previousPage(duration: d, curve: Curves.easeOut))
        .then((_) => turning = false);
    return false;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List>(
        future: data,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(
                child: TextButton(
                    onPressed: () =>
                        setState(() => data = sura(lang, widget.s)),
                    child: const Text('Нет связи. Повторить')));
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final list = snap.data!;
          final i = widget.n != null
              ? widget.n! - 1
              : (widget.r * list.length).floor();
          final a = list[i];
          final id = '${widget.s}:${a['aya']}';
          return Row(children: [
            Expanded(
              child: Center(
                child: NotificationListener<OverscrollNotification>(
                  onNotification: edge,
                  child: SingleChildScrollView(
                    physics: const ClampingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 24, 4, 24),
                    child: Column(children: [
                      if (widget.title != null)
                        Text(widget.title!,
                            style: const TextStyle(color: gold, fontSize: 18)),
                      Text(a['arabic_text'],
                          textDirection: TextDirection.rtl,
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: size + 9, height: 2)),
                      const SizedBox(height: 20),
                      Text(a['translation'],
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: size, height: 1.5)),
                      const SizedBox(height: 16),
                      Text(
                          'Сура ${widget.s}, аят ${a['aya']}\nПеревод: '
                          '${lang == 'ru' ? 'Абу Адель' : 'Шамсуддин Хакимов'}, QuranEnc.com',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white60)),
                    ]),
                  ),
                ),
              ),
            ),
            Column(mainAxisAlignment: MainAxisAlignment.end, children: [
              IconButton(
                  iconSize: 32,
                  color: gold,
                  icon: Icon(saved.contains(id)
                      ? Icons.favorite
                      : Icons.favorite_border),
                  onPressed: () => toggle(id)),
              ValueListenableBuilder(
                  valueListenable: playing,
                  builder: (_, v, __) => IconButton(
                      iconSize: 32,
                      icon: Icon(v == id ? Icons.stop : Icons.volume_up),
                      onPressed: () => listen(id))),
              IconButton(
                  iconSize: 32,
                  icon: const Icon(Icons.share),
                  onPressed: () => SharePlus.instance.share(ShareParams(
                      text: '${a['arabic_text']}\n\n${a['translation']}\n\n'
                          'Коран $id (QuranEnc.com)'))),
              const SizedBox(height: 60),
            ]),
          ]);
        },
      );
}

class Reader extends StatefulWidget {
  const Reader(this.ids, {super.key});
  final List<String> ids;
  @override
  State<Reader> createState() => _ReaderState();
}

class _ReaderState extends State<Reader> {
  final pages = PageController();
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
      valueListenable: app,
      builder: (_, __, ___) => Scaffold(
          backgroundColor: back,
          appBar: AppBar(backgroundColor: back),
          body: PageView(
              controller: pages,
              scrollDirection: Axis.vertical,
              children: [
                for (final id in widget.ids)
                  Ayah(int.parse(id.split(':')[0]), 0,
                      key: ValueKey('$id$lang'),
                      n: int.parse(id.split(':')[1]),
                      pages: pages)
              ])));
}

void open(BuildContext c, List<String> ids) =>
    Navigator.push(c, MaterialPageRoute(builder: (_) => Reader(ids)));

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int tab = 0;
  String status = 'Скачать весь Коран (для чтения без интернета)';
  bool loading = false;
  final pages = PageController();
  final picks = <int, (int, double)>{};

  Widget feed() {
    final all = moods.values.expand((e) => e).toList();
    final today = all[DateTime.now().difference(DateTime(2027)).inDays.abs() %
            all.length]
        .split(':');
    return PageView.builder(
        controller: pages,
        scrollDirection: Axis.vertical,
        itemBuilder: (_, i) {
          if (i == 0) {
            return Ayah(int.parse(today[0]), 0,
                key: ValueKey('day$lang'),
                n: int.parse(today[1]),
                title: 'Аят дня',
                pages: pages);
          }
          final p = picks.putIfAbsent(
              i, () => (rnd.nextInt(114) + 1, rnd.nextDouble()));
          return Ayah(p.$1, p.$2, key: ValueKey('$i$lang'), pages: pages);
        });
  }

  Widget savedTab() => ListView(padding: const EdgeInsets.all(12), children: [
        if (saved.isEmpty)
          const ListTile(title: Text('Нажми на сердечко, и аят появится здесь')),
        for (final id in saved.reversed)
          Card(
              child: FutureBuilder<List>(
                  future: sura(lang, int.parse(id.split(':')[0])),
                  builder: (_, snap) => ListTile(
                      title: Text('Сура ${id.replaceFirst(':', ', аят ')}'),
                      subtitle: Text(
                          snap.data?[int.parse(id.split(':')[1]) - 1]
                                  ['translation'] ??
                              '…',
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis),
                      trailing: IconButton(
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => toggle(id)),
                      onTap: () => open(context, [id]))))
      ]);

  Widget moodTab() => ListView(children: [
        for (final m in moods.entries)
          ListTile(
              contentPadding: const EdgeInsets.all(20),
              title: Text(m.key, style: const TextStyle(fontSize: 22)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => open(context, m.value))
      ]);

  Future<void> download() async {
    if (loading) return;
    loading = true;
    final l = lang;
    try {
      for (var n = 1; n <= 114; n++) {
        await sura(l, n);
        setState(() => status = 'Скачано сур: $n из 114');
      }
    } catch (_) {
      setState(() => status = 'Нет связи. Нажми, чтобы продолжить');
    }
    loading = false;
  }

  void apply(Future<bool> f) => app.value++;

  Widget settings() => ListView(padding: const EdgeInsets.all(16), children: [
        const Text('Язык перевода'),
        Wrap(spacing: 8, children: [
          for (final l in ['ru', 'ky'])
            ChoiceChip(
                label: Text(l == 'ru' ? 'Русский' : 'Кыргызча'),
                selected: lang == l,
                onSelected: (_) => apply(prefs.setString('lang', l)))
        ]),
        const SizedBox(height: 24),
        const Text('Размер текста'),
        Slider(
            min: 15,
            max: 27,
            value: size,
            onChanged: (v) => apply(prefs.setDouble('size', v))),
        const Text('Фон'),
        Row(children: [
          for (var i = 0; i < backs.length; i++)
            IconButton(
                iconSize: 44,
                color: backs[i],
                icon: const Icon(Icons.circle),
                style: IconButton.styleFrom(
                    side: BorderSide(
                        color: back == backs[i] ? gold : Colors.white24)),
                onPressed: () => apply(prefs.setInt('back', i)))
        ]),
        const SizedBox(height: 24),
        OutlinedButton(onPressed: download, child: Text(status)),
      ]);

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
      valueListenable: app,
      builder: (_, __, ___) => Scaffold(
          backgroundColor: back,
          body: SafeArea(
              child: IndexedStack(
                  index: tab,
                  children: [feed(), moodTab(), savedTab(), settings()])),
          bottomNavigationBar: NavigationBar(
              backgroundColor: back,
              selectedIndex: tab,
              onDestinationSelected: (i) => setState(() => tab = i),
              destinations: const [
                NavigationDestination(icon: Icon(Icons.menu_book), label: 'Лента'),
                NavigationDestination(icon: Icon(Icons.spa), label: 'Темы'),
                NavigationDestination(icon: Icon(Icons.favorite), label: 'Сохранённые'),
                NavigationDestination(icon: Icon(Icons.settings), label: 'Настройки'),
              ])));
}
