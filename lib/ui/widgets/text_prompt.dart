import 'package:flutter/material.dart';

import '../premium/premium.dart';
import '../theme.dart';

/// A small window that asks for one line of text (a friend's code, my name).
/// It closes with the text, or with null when the player does not want to.
///
/// On a phone held sideways the browser's bar takes a part of the screen and
/// the keyboard half of the rest: then only the field and its buttons are
/// left, in one row.
class TextPrompt extends StatefulWidget {
  const TextPrompt({
    super.key,
    required this.icon,
    required this.title,
    required this.hint,
    required this.note,
    required this.maxLength,
    required this.cancel,
    required this.confirm,
    this.text = '',
    this.capitalization = TextCapitalization.none,
    this.check,
  });

  final IconData icon;
  final String title;

  /// In the empty field until it is tapped.
  final String hint;

  /// Under the field: what to write, or what it is for.
  final String note;
  final int maxLength;
  final String cancel;
  final String confirm;
  final String text;
  final TextCapitalization capitalization;

  /// What is wrong with a text (shown instead of [note]), or null.
  final String? Function(String text)? check;

  @override
  State<TextPrompt> createState() => _TextPromptState();
}

class _TextPromptState extends State<TextPrompt> {
  late final TextEditingController _text = TextEditingController(text: widget.text);
  final FocusNode _focus = FocusNode();

  /// The field keeps its text and the keyboard when the window changes.
  final GlobalKey _field = GlobalKey();
  String? _wrong;

  /// Room the whole window needs (its note on two lines).
  static const double _whole = 240;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
  }

  void _onFocus() => setState(() {});

  @override
  void dispose() {
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  void _done() {
    final wrong = widget.check?.call(_text.text);
    if (wrong == null) {
      Navigator.of(context).pop(_text.text.trim());
    } else {
      setState(() => _wrong = wrong);
    }
  }

  void _cancel() => Navigator.of(context).pop();

  @override
  Widget build(BuildContext context) {
    return DialogPop(
      child: Dialog(
        backgroundColor: PastraColors.nightMid,
        surfaceTintColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: PastraColors.edge),
        ),
        child: LayoutBuilder(
          builder: (context, box) {
            final low = box.maxHeight < _whole;
            return ConstrainedBox(
              constraints: BoxConstraints(maxWidth: low ? 620 : 420),
              child: Padding(padding: EdgeInsets.all(low ? 12 : 20), child: low ? _row() : _window()),
            );
          },
        ),
      ),
    );
  }

  Widget _window() => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Icon(widget.icon, color: PastraColors.gold, size: 26),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  widget.title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: PastraColors.text, fontSize: 20, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _input(),
          const SizedBox(height: 8),
          _note(),
          const SizedBox(height: 16),
          Row(
            children: <Widget>[
              Expanded(child: GlassButton(label: widget.cancel, height: 46, padding: _tight, onPressed: _cancel)),
              const SizedBox(width: 12),
              Expanded(
                child: GoldButton(label: widget.confirm, height: 46, fontSize: 16, padding: _tight, onPressed: _done),
              ),
            ],
          ),
        ],
      );

  Widget _row() => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              GlassIconButton(icon: Icons.close_rounded, size: 46, tooltip: widget.cancel, onPressed: _cancel),
              const SizedBox(width: 10),
              Expanded(child: _input()),
              const SizedBox(width: 10),
              GoldButton(label: widget.confirm, height: 46, fontSize: 16, padding: _tight, onPressed: _done),
            ],
          ),
          const SizedBox(height: 6),
          _note(),
        ],
      );

  static const EdgeInsets _tight = EdgeInsets.symmetric(horizontal: 14);

  Widget _input() => TextField(
        key: _field,
        controller: _text,
        focusNode: _focus,
        autofocus: true,
        maxLength: widget.maxLength,
        autocorrect: false,
        textCapitalization: widget.capitalization,
        textInputAction: TextInputAction.done,
        textAlign: TextAlign.center,
        style: const TextStyle(color: PastraColors.text, fontSize: 20, height: 1.2, fontWeight: FontWeight.w800),
        decoration: InputDecoration(
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          // (With the cursor in it the example would be crossed out.)
          hintText: _focus.hasFocus ? null : widget.hint,
          hintStyle: const TextStyle(color: PastraColors.muted, fontSize: 20, height: 1.2, fontWeight: FontWeight.w700),
          counterText: '',
        ),
        onChanged: (_) {
          if (_wrong != null) setState(() => _wrong = null);
        },
        onSubmitted: (_) => _done(),
      );

  Widget _note() => Text(
        _wrong ?? widget.note,
        textAlign: TextAlign.center,
        style: TextStyle(color: _wrong == null ? PastraColors.muted : PastraColors.coral, fontSize: 13, height: 1.3),
      );
}
