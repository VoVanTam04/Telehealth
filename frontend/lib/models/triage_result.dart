class TriageResult {
  final int triageId;
  final double riskScore;
  final String riskLabel;
  final String advice;
  final List<String> suggestedSpecialties;
  final List<TriageDoctor> doctors;

  TriageResult({
    required this.triageId,
    required this.riskScore,
    required this.riskLabel,
    required this.advice,
    required this.suggestedSpecialties,
    required this.doctors,
  });

  factory TriageResult.fromJson(Map<String, dynamic> j) => TriageResult(
        triageId: j['triageId'] as int,
        riskScore: (j['riskScore'] as num).toDouble(),
        riskLabel: j['riskLabel'] as String,
        advice: j['advice'] as String,
        suggestedSpecialties:
            (j['suggestedSpecialties'] as List).map((e) => e.toString()).toList(),
        doctors: (j['doctors'] as List)
            .map((e) => TriageDoctor.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class TriageDoctor {
  final int id;
  final String name;
  final String? specialty;
  final int? fee;
  final String? city;

  TriageDoctor({required this.id, required this.name, this.specialty, this.fee, this.city});

  factory TriageDoctor.fromJson(Map<String, dynamic> j) => TriageDoctor(
        id: j['id'] as int,
        name: j['name'] as String,
        specialty: j['specialty'] as String?,
        fee: j['fee'] as int?,
        city: j['city'] as String?,
      );
}
