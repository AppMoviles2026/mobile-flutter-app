class Metric {
  const Metric(this.name, this.value, this.source, this.period);
  final String name, value, source, period;
}

abstract interface class ResultRepository {
  List<Metric> metrics();
}
