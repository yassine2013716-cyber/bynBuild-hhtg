import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'content.dart';

class AdhkarPage extends StatelessWidget {
  const AdhkarPage({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('الأذكار والأدعية')),
      body: ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: kCats.length,
        itemBuilder: (c, i) {
          final k = kCats[i];
          return Card(
            child: ListTile(
              leading: Icon(k.icon, color: cs.primary),
              title: Text(k.name),
              subtitle: Text('${k.items.length} ذكر'),
              trailing: const Icon(Icons.chevron_left),
              onTap: () => Navigator.push(c, MaterialPageRoute(builder: (_) => CatPage(k))),
            ),
          );
        },
      ),
    );
  }
}

class CatPage extends StatelessWidget {
  final Cat cat;
  const CatPage(this.cat, {super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(cat.name)),
      body: ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: cat.items.length,
        itemBuilder: (c, i) {
          final m = cat.items[i];
          return Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SelectableText(m.t, style: const TextStyle(fontSize: 18, height: 1.9)),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(child: Text('المصدر: ${m.s}', style: TextStyle(fontSize: 13, color: cs.primary))),
                  IconButton(
                    icon: const Icon(Icons.copy, size: 20),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: '${m.t}\n(${m.s})'));
                      ScaffoldMessenger.of(c).showSnackBar(const SnackBar(content: Text('تم النسخ')));
                    },
                  ),
                ]),
              ]),
            ),
          );
        },
      ),
    );
  }
}
