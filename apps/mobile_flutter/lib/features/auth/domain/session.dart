class Account {
  const Account({required this.id, this.displayName});

  factory Account.fromJson(Map<String, dynamic> json) => Account(
        id: json['id'] as String,
        displayName: json['display_name'] as String?,
      );

  final String id;
  final String? displayName;

  String get title => (displayName?.trim().isNotEmpty ?? false) ? displayName!.trim() : 'Аккаунт';
}

class Session {
  const Session({required this.token, required this.expiresIn, required this.account});

  factory Session.fromTokenJson(Map<String, dynamic> json) => Session(
        token: json['access_token'] as String,
        expiresIn: (json['expires_in'] as num?)?.toInt() ?? 0,
        account: Account.fromJson(json['account'] as Map<String, dynamic>),
      );

  final String token;
  final int expiresIn;
  final Account account;
}
