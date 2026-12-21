class EditHistory<T> {
  EditHistory({this.limit = 50}) : assert(limit > 0);

  final int limit;
  final _entries = <T>[];
  List<T>? _redoEntries;
  bool _gestureActive = false;
  bool _gestureRecorded = false;

  bool get canUndo => _entries.isNotEmpty;
  bool get canRedo => _redoEntries?.isNotEmpty ?? false;

  void beginGesture() {
    _gestureActive = true;
    _gestureRecorded = false;
  }

  void endGesture() {
    _gestureActive = false;
    _gestureRecorded = false;
  }

  void record(T Function() snapshot, {bool continuous = false}) {
    if (continuous && _gestureActive && _gestureRecorded) return;
    _gestureRecorded = continuous && _gestureActive;
    _entries.add(snapshot());
    _redoEntries?.clear();
    if (_entries.length > limit) _entries.removeAt(0);
  }

  T? undo(T Function() snapshot) {
    endGesture();
    if (!canUndo) return null;
    (_redoEntries ??= <T>[]).add(snapshot());
    return _entries.removeLast();
  }

  T? redo(T Function() snapshot) {
    endGesture();
    final entries = _redoEntries;
    if (entries == null || entries.isEmpty) return null;
    _entries.add(snapshot());
    return entries.removeLast();
  }

  void clear() {
    _entries.clear();
    _redoEntries?.clear();
    endGesture();
  }
}
