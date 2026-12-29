import 'package:altme/app/app.dart';
import 'package:altme/dashboard/dashboard.dart';
import 'package:json_annotation/json_annotation.dart';
import 'package:uuid/uuid.dart';

part 'credential.g.dart';

@JsonSerializable(explicitToJson: true)
class Credential {
  Credential(
    this.id,
    this.context,
    this.type,
    this.issuer,
    this.expirationDate,
    this.issuanceDate,
    this.proof,
    this.credentialSubjectModel,
    this.description,
    this.name,
    this.credentialStatus,
    this.evidence,
  );

  factory Credential.fromJson(Map<String, dynamic> json) {
    if (json['type'] == 'VerifiableCredential') {
      final dummy = Credential.dummy();
      return dummy;
    }
    // VCDM 2.0 allows several subjects; the preview shows the first.
    final subject = json['credentialSubject'];
    if (subject is List) {
      final first = subject.whereType<Map<String, dynamic>>().firstOrNull;
      return _$CredentialFromJson({
        ...json,
        'credentialSubject': first ?? <String, dynamic>{},
      });
    }
    final credential = _$CredentialFromJson(json);
    return credential;
  }

  factory Credential.dummy() {
    final dummyCredential = Credential(
      'dummy1',
      ['dummy2'],
      [''],
      'dummy4',
      'dummy5',
      '', //date
      [Proof.dummy()],
      DefaultCredentialSubjectModel(
        id: 'dummy7',
        type: 'dummy8',
        issuedBy: const Author(''),
      ),
      [Translation('en', '')],
      [Translation('en', '')],
      CredentialStatusField.emptyCredentialStatusField(),
      [Evidence.emptyEvidence()],
    );
    return dummyCredential;
  }
  @JsonKey(fromJson: fromJsonId)
  final String id;
  @JsonKey(name: '@context')
  final List<dynamic>? context;
  final List<String> type;
  final dynamic issuer;
  @JsonKey(fromJson: _fromJsonTranslations)
  final List<Translation> description;
  @JsonKey(defaultValue: <Translation>[], fromJson: _fromJsonTranslations)
  final List<Translation> name;
  @JsonKey(defaultValue: '')
  final String expirationDate;
  @JsonKey(defaultValue: '')
  final String issuanceDate;
  @JsonKey(fromJson: _fromJsonProofs)
  final List<Proof> proof;
  @JsonKey(name: 'credentialSubject')
  final CredentialSubjectModel credentialSubjectModel;
  @JsonKey(fromJson: _fromJsonEvidence)
  final List<Evidence> evidence;
  final dynamic credentialStatus;

  Map<String, dynamic> toJson() => _$CredentialToJson(this);

  Credential copyWith({
    String? id,
    List<dynamic>? context,
    List<String>? type,
    String? issuer,
    String? expirationDate,
    String? issuanceDate,
    List<Proof>? proof,
    CredentialSubjectModel? credentialSubjectModel,
    List<Translation>? description,
    List<Translation>? name,
    dynamic credentialStatus,
    List<Evidence>? evidence,
  }) {
    final credential = Credential(
      id ?? this.id,
      context ?? this.context,
      type ?? this.type,
      issuer ?? this.issuer,
      expirationDate ?? this.expirationDate,
      issuanceDate ?? this.issuanceDate,
      proof ?? this.proof,
      credentialSubjectModel ?? this.credentialSubjectModel,
      description ?? this.description,
      name ?? this.name,
      credentialStatus ?? this.credentialStatus,
      evidence ?? this.evidence,
    );
    return credential;
  }

  static List<Proof> _fromJsonProofs(dynamic json) {
    if (json == null) {
      return [Proof.dummy()];
    }
    if (json is List) {
      final proofs = json
          .map((dynamic e) => Proof.fromJson(e as Map<String, dynamic>))
          .toList();
      return proofs;
    }
    return [Proof.fromJson(json as Map<String, dynamic>)];
  }

  static List<Translation> _fromJsonTranslations(dynamic json) {
    if (json == null || json == '') {
      return [];
    }
    if (json is List) {
      final translations = json
          .map((dynamic e) => Translation.fromJson(e as Map<String, dynamic>))
          .toList();
      return translations;
    }
    if (json is String) {
      return [Translation('en', json)];
    }
    return [Translation.fromJson(json as Map<String, dynamic>)];
  }

  static List<Evidence> _fromJsonEvidence(dynamic json) {
    if (json == null) {
      return [Evidence.emptyEvidence()];
    }
    if (json is List) {
      final evidenceList = json
          .map((dynamic e) => Evidence.fromJson(e as Map<String, dynamic>))
          .toList();
      return evidenceList;
    }
    return [Evidence.fromJson(json as Map<String, dynamic>)];
  }

  static Credential fromJsonOrDummy(Map<String, dynamic> data) {
    try {
      final credential = Credential.fromJson(data);
      return credential;
    } catch (e) {
      final dummy = Credential.dummy();
      return dummy;
    }
  }

  static String fromJsonId(dynamic json) {
    if (json == null || json == '') {
      final uuid = const Uuid().v4();
      return uuid;
    } else {
      final jsonString = json.toString();
      return jsonString;
    }
  }
}
