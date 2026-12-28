import 'package:flutter/material.dart';

import '../data/api_source.dart';
import '../data/crud_source.dart';
import '../schema/page_schema.dart';
import 'crud_message.dart';
import 'crud_page.dart';
import 'crud_scope.dart';

/// The first screen: the pages the person may open, by group. Child pages open from their parent's rows.
class CrudMenu extends StatefulWidget {
  const CrudMenu({super.key, required this.title, required this.languages, required this.onLanguage});

  final String title;
  final List<String> languages;
  final ValueChanged<String> onLanguage;

  @override
  State<CrudMenu> createState() => _CrudMenuState();
}

class _CrudMenuState extends State<CrudMenu> {
  CrudResult<List<PageInfo>>? _pages;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load();
  }

  Future<void> _load() async {
    final result = await CrudScope.of(context).source.menu();
    if (mounted) setState(() => _pages = result);
  }

  @override
  Widget build(BuildContext context) {
    final source = CrudScope.of(context).source;
    final pages = _pages;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title.isEmpty ? source.text('Menu') : source.text(widget.title)),
        actions: [
          if (widget.languages.length > 1)
            PopupMenuButton<String>(
              icon: const Icon(Icons.translate),
              tooltip: source.text('Language'),
              onSelected: widget.onLanguage,
              itemBuilder: (_) => [
                for (final language in widget.languages)
                  CheckedPopupMenuItem(value: language, checked: language == source.culture, child: Text(_names[language.split('-').first] ?? language)),
              ],
            ),
          if (source is ApiSource && source.auth.enabled)
            IconButton(icon: const Icon(Icons.logout), tooltip: source.text('Sign out'), onPressed: source.auth.signOut),
        ],
      ),
      body: switch (pages) {
        null => const Center(child: CircularProgressIndicator()),
        CrudResult(ok: false) => CrudMessage.failure(pages, source, _load),
        _ => RefreshIndicator(onRefresh: _load, child: ListView(children: _entries(pages.value!))),
      },
    );
  }

  List<Widget> _entries(List<PageInfo> pages) {
    final groups = <String, List<PageInfo>>{};
    for (final page in pages.where((p) => p.parent == null)) {
      (groups[page.group ?? ''] ??= []).add(page);
    }
    return [
      for (final MapEntry(key: group, value: items) in groups.entries) ...[
        if (group.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
            child: Semantics(header: true, child: Text(group, style: Theme.of(context).textTheme.titleSmall)),
          ),
        for (final page in items)
          ListTile(
            title: Text(page.title),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => CrudPageView(page.id, title: page.title))),
          ),
      ],
    ];
  }
}

const _names = {'en': 'English', 'ar': 'العربية'};
