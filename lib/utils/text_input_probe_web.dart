import 'package:web/web.dart' as web;

/// Flutter Web edits text through a hidden DOM input. Keep global record
/// shortcuts away from that input so the browser/Flutter text undo still runs.
bool get isPlatformTextInputFocused {
  final active = web.document.activeElement;
  if (active == null) return false;
  final tag = active.tagName.toLowerCase();
  if (tag == 'input' || tag == 'textarea') return true;
  final editable = active.getAttribute('contenteditable');
  return editable == '' || editable == 'true';
}
