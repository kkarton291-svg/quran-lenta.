import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData.dark(useMaterial3: true),
    home: const Feed()));

const keys = {'ru': 'russian_aboadel', 'ky': 'kyrgyz_hakimov'};
final cache = <String, List>{};
final rnd = Random();

Future<List> sura(String lang, int n) async {
  final id = '$lang$n';
  if (cache[id] != null) return cache[id]!;
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final req = await client.getUrl(Uri.parse(
        'https://quranenc.com/api/v1/translation/sura/${keys[lang]}/$n'));
    final res = await req.close();
    if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
    final body = await res.transform(utf8.decoder).join();
    return cache[id] = jsonDecode(body)['result'] as List;
  } finally {
    client.close();
  }
}

class Feed extends StatefulWidget {
  const Feed({super.key});
  @override
  State<Feed> createState() => _FeedState();
}

class _FeedState extends State<Feed> {
  String lang = 'ru';
  Set<String> saved = {};
  final picks = <int, (int, double)>{};

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) => setState(
        () => saved = (p.getStringList('saved') ?? []).toSet()));
  }

  Future<void> toggle(String id) async {
    setState(() => saved.contains(id) ? saved.remove(id) : saved.add(id));
    final p = await SharedPreferences.getInstance();
    await p.setStringList('saved', saved.toList());
  }

  void showSaved() => showModalBottomSheet(
      context: context,
      builder: (_) => ListView(children: [
            if (saved.isEmpty) const ListTile(title: Text('Пока пусто')),
            for (final id in saved)
              ListTile(
                  title: Text('Сура ${id.split(':')[0]}, аят ${id.split(':')[1]}'),
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.push(context,
                        MaterialPageRoute(builder: (_) => Scaffold(
                            appBar: AppBar(),
                            body: page(int.parse(id.split(':')[0]),
                                ayah: int.parse(id.split(':')[1])))));
                  })
          ]));

  Widget page(int s, {int? ayah, double r = 0}) {
    return FutureBuilder<List>(
      key: ValueKey('$lang$s$ayah$r'),
      future: sura(lang, s),
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(
              child: TextButton(
                  onPressed: () => setState(() {}),
                  child: const Text('Нет связи. Повторить')));
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final list = snap.data!;
        final a = list[ayah != null ? ayah - 1 : (r * list.length).floor()];
        final id = '$s:${a['aya']}';
        return Stack(children: [
          Center(
            child: SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(24, 90, 72, 60),
              child: Column(children: [
                Text(a['arabic_text'],
                    textDirection: TextDirection.rtl,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 30, height: 2)),
                const SizedBox(height: 24),
                Text(a['translation'],
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 19, height: 1.5)),
                const SizedBox(height: 16),
                Text('Сура $s, аят ${a['aya']}\nПеревод: '
                    '${lang == 'ru' ? 'Абу Адель' : 'Шамсуддин Хакимов'}, QuranEnc.com',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white60)),
              ]),
            ),
          ),
          if (ayah == null)
            Positioned(
              right: 8,
              bottom: 100,
              child: Column(children: [
                IconButton(
                    iconSize: 36,
                    icon: Icon(saved.contains(id)
                        ? Icons.favorite
                        : Icons.favorite_border),
                    onPressed: () => toggle(id)),
                IconButton(
                    iconSize: 36,
                    icon: const Icon(Icons.share),
                    onPressed: () => SharePlus.instance.share(ShareParams(
                        text: '${a['arabic_text']}\n\n${a['translation']}\n\n'
                            'Коран $id (QuranEnc.com)'))),
              ]),
            ),
        ]);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0E2A24),
      body: SafeArea(
        child: Stack(children: [
          PageView.builder(
            scrollDirection: Axis.vertical,
            itemBuilder: (_, i) {
              final p = picks.putIfAbsent(
                  i, () => (rnd.nextInt(114) + 1, rnd.nextDouble()));
              return page(p.$1, r: p.$2);
            },
          ),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (final l in ['ru', 'ky'])
              TextButton(
                  onPressed: () => setState(() => lang = l),
                  child: Text(l == 'ru' ? 'Русский' : 'Кыргызча',
                      style: TextStyle(
                          color: lang == l ? Colors.white : Colors.white38))),
            IconButton(
                icon: const Icon(Icons.bookmarks_outlined),
                onPressed: showSaved),
          ]),
        ]),
      ),
    );
  }
}
