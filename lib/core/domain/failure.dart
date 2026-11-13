class Failure implements Exception {
  const Failure(this.message, {this.status, this.fields = const {}});
  final String message;
  final int? status;
  final Map<String, String> fields;

  @override
  String toString() => [message, ...fields.values].join('\n');
}

class PagedResult<T> {
  const PagedResult(this.items, this.total, this.index, this.size);
  final List<T> items;
  final int total, index, size;
  bool get hasNext => (index + 1) * size < total;
}
