class UserModel {
  final String uid;
  final String name;
  final String email;
  final String memberId; // Employee ID or Student ID (normalized UPPERCASE)
  final String idType; // 'Employee ID' or 'Student ID'
  final String organization; // Optional company / university / batch name
  final String photoUrl;

  UserModel({
    required this.uid,
    required this.name,
    required this.email,
    required this.memberId,
    this.idType = 'Employee ID',
    this.organization = '',
    this.photoUrl = '',
  });

  // Backward compatibility getters for shared widgets
  String get id => uid;
  String get companyId => memberId;
  String get department => organization;
  bool get hasCompleteProfile => memberId.trim().isNotEmpty && name.trim().isNotEmpty;

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      uid: (json['uid'] ?? json['id'] ?? '').toString(),
      name: (json['name'] ?? json['fullName'] ?? '').toString(),
      email: (json['email'] ?? '').toString().toLowerCase(),
      memberId: (json['memberId'] ?? json['companyId'] ?? '').toString().trim().toUpperCase(),
      idType: (json['idType'] ?? 'Employee ID').toString(),
      organization: (json['organization'] ?? json['department'] ?? '').toString(),
      photoUrl: (json['photoUrl'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'uid': uid,
      'name': name,
      'email': email.toLowerCase(),
      'memberId': memberId.trim().toUpperCase(),
      'idType': idType,
      'organization': organization,
      'photoUrl': photoUrl,
    };
  }

  UserModel copyWith({
    String? name,
    String? memberId,
    String? idType,
    String? organization,
    String? photoUrl,
  }) {
    return UserModel(
      uid: uid,
      name: name ?? this.name,
      email: email,
      memberId: (memberId ?? this.memberId).trim().toUpperCase(),
      idType: idType ?? this.idType,
      organization: organization ?? this.organization,
      photoUrl: photoUrl ?? this.photoUrl,
    );
  }
}
