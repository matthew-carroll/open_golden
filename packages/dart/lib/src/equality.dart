/// Deep value equality helper for JSON-compatible structures and lists.
bool deepEquals(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a == null || b == null) return false;
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!deepEquals(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (!b.containsKey(entry.key)) return false;
      if (!deepEquals(entry.value, b[entry.key])) return false;
    }
    return true;
  }
  return a == b;
}

/// Order-independent hash code for maps and order-dependent hash for lists.
int deepHash(Object? value) {
  if (value == null) return 0;
  if (value is List) {
    return Object.hashAll(value.map(deepHash));
  }
  if (value is Map) {
    var hash = 0;
    for (final entry in value.entries) {
      hash ^= Object.hash(entry.key, deepHash(entry.value));
    }
    return hash;
  }
  return value.hashCode;
}
