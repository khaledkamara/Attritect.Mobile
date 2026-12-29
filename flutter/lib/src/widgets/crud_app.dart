import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../data/api_source.dart';
import '../data/crud_files.dart';
import '../data/crud_source.dart';
import '../format/crud_format.dart';
import 'crud_menu.dart';
import 'crud_scope.dart';
import 'crud_sign_in.dart';

/// A whole app from the pages of a [source]: sign-in when the source needs it, a menu, lists, search and forms.
///
/// ```dart
/// void main() => runApp(CrudApp(title: 'Shop', source: MemorySource(pages: crudPages)));
/// ```
class CrudApp extends StatefulWidget {
  const CrudApp({
    super.key,
    required this.source,
    this.title = '',
    this.languages = const ['en'],
    this.color = Colors.indigo,
    this.pageSize = 25,
    this.fields = const {},
    this.rows = const {},
    this.actions = const {},
    this.onLink,
    this.toZone,
    this.files,
  });

  final CrudSource source;
  final String title;

  /// The languages people can switch between, such as `['en', 'ar-SA']`. The app starts in the phone's language if listed.
  final List<String> languages;

  /// The color the theme is made from.
  final Color color;
  final int pageSize;
  final Map<String, FieldBuilder> fields;
  final Map<String, RowBuilder> rows;

  /// What row actions do: `{'orders.pay': (context, row) async => ...}`. Answer true when the row changed.
  final Map<String, RowActionHandler> actions;

  /// Opens links of row actions that aren't pages of this app.
  final LinkOpener? onLink;
  final ToZone? toZone;

  /// Chooses and saves files, for import and export: `DeviceFiles()`.
  final CrudFiles? files;

  @override
  State<CrudApp> createState() => _CrudAppState();
}

class _CrudAppState extends State<CrudApp> {
  late String _culture = _startCulture();
  late Future<void> _restored = _restore();

  String _startCulture() {
    final phone = WidgetsBinding.instance.platformDispatcher.locale.languageCode;
    return widget.languages.firstWhere((l) => l.split('-').first == phone, orElse: () => widget.languages.first);
  }

  Future<void> _restore() async {
    if (widget.source case final ApiSource api) await api.auth.restore();
  }

  @override
  void didUpdateWidget(CrudApp old) {
    super.didUpdateWidget(old);
    if (old.source != widget.source) _restored = _restore();
  }

  @override
  Widget build(BuildContext context) {
    final source = widget.source..culture = _culture;
    final parts = _culture.split('-');
    ThemeData theme(Brightness brightness) =>
        ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: widget.color, brightness: brightness));

    return CrudScope(
      source: source,
      pageSize: widget.pageSize,
      fields: widget.fields,
      rows: widget.rows,
      actions: widget.actions,
      onLink: widget.onLink,
      toZone: widget.toZone,
      files: widget.files,
      child: MaterialApp(
        // A new language starts from the menu again: every open page would be in the old one.
        key: ValueKey(_culture),
        title: widget.title,
        debugShowCheckedModeBanner: false,
        locale: Locale(parts.first, parts.length > 1 ? parts.last : null),
        supportedLocales: const [Locale('en'), Locale('ar'), Locale('ar', 'SA')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: theme(Brightness.light),
        darkTheme: theme(Brightness.dark),
        home: FutureBuilder(
          future: _restored,
          builder: (context, restored) {
            if (restored.connectionState != ConnectionState.done) return const Scaffold();
            final menu = CrudMenu(
              title: widget.title,
              languages: widget.languages,
              onLanguage: (language) => setState(() => _culture = language),
            );
            return source is ApiSource ? CrudSignInGate(source: source, child: menu) : menu;
          },
        ),
      ),
    );
  }
}
