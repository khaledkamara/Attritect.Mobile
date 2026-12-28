import 'package:flutter/material.dart';

import '../../schema/page_schema.dart';
import '../crud_scope.dart';
import 'date_input.dart';
import 'lookup_input.dart';
import 'text_input.dart';

/// The input for a field: your own from `CrudScope.fields`, else one chosen by the field's type.
class CrudInput extends StatelessWidget {
  const CrudInput({
    super.key,
    required this.schema,
    required this.field,
    required this.value,
    required this.onChanged,
    this.error,
    this.enabled = true,
  });

  final PageSchema schema;
  final FieldSchema field;
  final String value;
  final ValueChanged<String> onChanged;
  final String? error;
  final bool enabled;

  InputDecoration get decoration => InputDecoration(
        labelText: field.required ? '${field.label} *' : field.label,
        hintText: field.placeholder,
        errorText: error,
        errorMaxLines: 3,
        border: const OutlineInputBorder(),
        enabled: enabled,
      );

  @override
  Widget build(BuildContext context) {
    final custom = CrudScope.of(context).fields['${schema.page}.${field.name}'];
    if (custom != null) return custom(context, field, value, onChanged);
    if (field.choices != null) return _choices();
    if (field.lookupPage != null) return LookupInput(this);
    if (field.input == 'checkbox') return _switch(context);
    if (field.isDate) return DateInput(this);
    return TextInput(this);
  }

  Widget _choices() => DropdownButtonFormField<String>(
        key: ValueKey(value),
        initialValue: field.choices!.any((c) => c.value == value) ? value : null,
        isExpanded: true,
        decoration: decoration,
        items: [
          if (!field.required) const DropdownMenuItem(value: '', child: Text('')),
          for (final choice in field.choices!) DropdownMenuItem(value: choice.value, child: Text(choice.text)),
        ],
        onChanged: enabled ? (chosen) => onChanged(chosen ?? '') : null,
      );

  Widget _switch(BuildContext context) => SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(field.label),
        subtitle: error == null ? null : Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        value: value == 'true',
        onChanged: enabled ? (on) => onChanged('$on') : null,
      );
}
