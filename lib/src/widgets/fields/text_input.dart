import 'package:flutter/material.dart';

import '../../format/crud_text.dart';
import 'crud_input.dart';

/// Text and numbers. Arabic digits in a number are read as 0-9.
class TextInput extends StatefulWidget {
  const TextInput(this.input, {super.key});

  final CrudInput input;

  @override
  State<TextInput> createState() => _TextInputState();
}

class _TextInputState extends State<TextInput> {
  late final _text = TextEditingController(text: widget.input.value);

  bool get _number => widget.input.field.input == 'number';

  @override
  void didUpdateWidget(TextInput old) {
    super.didUpdateWidget(old);
    // Changed from outside, not by typing here.
    if (widget.input.value != old.input.value && widget.input.value != _read(_text.text)) _text.text = widget.input.value;
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  String _read(String typed) => _number ? latinDigits(typed).replaceAll('٫', '.').trim() : typed;

  @override
  Widget build(BuildContext context) {
    final field = widget.input.field;
    final long = field.input == 'textArea';
    return TextField(
      controller: _text,
      enabled: widget.input.enabled,
      maxLength: field.maxLength,
      minLines: long ? 3 : 1,
      maxLines: long ? 8 : 1,
      keyboardType: _number
          ? TextInputType.numberWithOptions(decimal: field.type != 'integer', signed: true)
          : field.pattern == 'email'
              ? TextInputType.emailAddress
              : null,
      textInputAction: long ? TextInputAction.newline : TextInputAction.next,
      decoration: widget.input.decoration.copyWith(counterText: long ? null : ''),
      onChanged: (typed) => widget.input.onChanged(_read(typed)),
    );
  }
}
