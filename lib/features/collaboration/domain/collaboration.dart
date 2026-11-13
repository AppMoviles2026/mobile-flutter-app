class Collaboration {
  const Collaboration(this.campaign, this.parties, this.state, this.deadline);
  final String campaign, parties, state, deadline;
}

abstract interface class CollaborationRepository {
  Collaboration active();
}
