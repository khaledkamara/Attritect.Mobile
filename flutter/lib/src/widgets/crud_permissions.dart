import 'package:flutter/material.dart';

import '../data/api_source.dart';
import '../data/crud_source.dart';
import '../schema/page_schema.dart';
import 'crud_confirm.dart';
import 'crud_message.dart';
import 'crud_scope.dart';

/// What one role may do, page by page. Each tick saves at once.
class CrudPermissions extends StatefulWidget {
  const CrudPermissions({super.key, required this.role, required this.title});

  /// The role's id.
  final String role;
  final String title;

  @override
  State<CrudPermissions> createState() => _CrudPermissionsState();
}

class _CrudPermissionsState extends State<CrudPermissions> {
  static const _page = 'crud-role-permissions', _everything = 'crud:*';

  List<CrudRow>? _catalog;
  CrudResult<Object?>? _failure;
  Map<String, String> _granted = const {}; // permission text in small letters → row id
  bool _canEdit = false, _busy = false;

  ApiSource get _api => CrudScope.of(context).source as ApiSource;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_catalog == null) _load();
  }

  Future<void> _load() async {
    final (schema, catalog) = await (_api.schema(_page), _api.permissionCatalog()).wait;
    if (!mounted) return;
    if (!schema.ok || !catalog.ok) return setState(() => _failure = schema.ok ? catalog : schema);
    _canEdit = schema.value!.permissions.create && schema.value!.permissions.delete;
    if (await _loadGranted() && mounted) {
      setState(() {
        _catalog = catalog.value;
        _failure = null;
      });
    }
  }

  Future<bool> _loadGranted() async {
    // The server decides how many rows one page has (100, unless it is set higher).
    final granted = <String, String>{};
    for (var page = 1, read = 0;; page++) {
      final rows = await _api.list(_page, CrudQuery(page: page, size: 1000, filters: {'roleId': widget.role}));
      if (!mounted) return false;
      if (!rows.ok) {
        setState(() => _failure = rows);
        return false;
      }
      final CrudRows(:items, :total) = rows.value!;
      for (final row in items) {
        granted['${row['permission']}'.toLowerCase()] = '${row['id']}';
      }
      if (items.isEmpty || (read += items.length) >= total) break;
    }
    setState(() => _granted = granted);
    return true;
  }

  bool _has(String permission) => _granted.containsKey(permission.toLowerCase());

  Future<void> _set(String permission, bool on) async {
    setState(() => _busy = true);
    final id = _granted[permission.toLowerCase()];
    final result = on
        ? await _api.save(_page, null, {'roleId': int.tryParse(widget.role) ?? widget.role, 'permission': permission})
        : id == null
            ? null
            : await _api.delete(_page, id);
    if (!mounted) return;
    if (result != null && !result.ok) showProblem(context, result.problem);
    await _loadGranted();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = _api.text, catalog = _catalog;
    return Scaffold(
      appBar: AppBar(title: Text('${t('Permissions')} · ${widget.title}')),
      body: _failure != null
          ? CrudMessage.failure(_failure!, _api, _load)
          : catalog == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  children: [
                    _tick(_everything, t('Everything'), subtitle: t('(except permanent delete and special rights)')),
                    for (final entry in catalog) _entry(entry),
                    if (_others(catalog) case final others when others.isNotEmpty)
                      Padding(padding: const EdgeInsets.all(16), child: Text('${t('Other permissions of this role')}: ${others.join(', ')}')),
                  ],
                ),
    );
  }

  Widget _entry(CrudRow entry) {
    final t = _api.text, prefix = 'crud:${entry['permission']}:', all = '$prefix*';
    final actions = (entry['actions'] as List).cast<String>(), rights = (entry['rights'] as List).cast<String>();
    final granted = _has(_everything) || _has(all);
    final given = [
      if (granted) t('All'),
      for (final action in actions) if (_has('$prefix$action')) t('action:$action'),
      for (final right in rights) if (_has('$prefix$right')) _right(right),
    ];
    return ExpansionTile(
      title: Text('${entry['title']}'),
      subtitle: Text(given.isEmpty ? '—' : given.join(', ')),
      children: [
        _tick(all, t('All'), implied: _has(_everything)),
        // "All" covers every action except deleting for good, which always needs its own tick.
        for (final action in actions) _tick('$prefix$action', t('action:$action'), implied: granted && action != 'purge'),
        for (final right in rights) _tick('$prefix$right', _right(right)),
      ],
    );
  }

  Widget _tick(String permission, String title, {String? subtitle, bool implied = false}) => CheckboxListTile(
        title: Text(title),
        subtitle: implied ? Text(_api.text('Included in All')) : (subtitle == null ? null : Text(subtitle)),
        value: implied || _has(permission),
        onChanged: !_canEdit || _busy || implied ? null : (on) => _set(permission, on == true),
      );

  String _right(String right) {
    final t = _api.text;
    if (right == 'all') return t('All rows');
    final at = right.lastIndexOf(':');
    return at < 0 ? right : '${right.substring(0, at)}: ${t('action:${right.substring(at + 1)}')}';
  }

  List<String> _others(List<CrudRow> catalog) {
    final known = [for (final entry in catalog) 'crud:${entry['permission']}:'.toLowerCase()];
    return [for (final name in _granted.keys) if (name != _everything && !known.any(name.startsWith)) name]..sort();
  }
}
