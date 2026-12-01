class User {
  final String _id;
  final String _username;
  final String? _email;
  final bool _emailConfirmed;
  final bool _googleLinked;
  /// `false` for an account created with Google: it has no password to change.
  final bool _hasPassword;
  final List<String>? _favoriteGenres;
  final String _privacyLevel;
  final bool  _premiumUser;
  final DateTime? _endSubscriptionDate;

  User({
    required this._id,
    required this._username,
    required this._email,
    this._emailConfirmed = false,
    this._googleLinked = false,
    this._hasPassword = true,
    this._favoriteGenres,
    this._privacyLevel = 'Friends',
    this._premiumUser = false,
    this._endSubscriptionDate,
  });

  String        get id => _id;
  String?       get email => _email;
  String        get username => _username;
  bool          get isEmailConfirmed => _emailConfirmed;
  List<String>  get favoriteGenres => _favoriteGenres ?? [];
  String        get privacyLevel => _privacyLevel; 
  bool          get premiumUser => _premiumUser;
  bool          get googleLinked => _googleLinked;
  bool          get hasPassword => _hasPassword;
  DateTime?     get endSubscriptionDate => _endSubscriptionDate;

  User copyWith({
    String? id,
    String? username,
    String? email,
    bool? emailConfirmed,
    bool? googleLinked,
    bool? hasPassword,
    List<String>? favoriteGenres,
    String? privacyLevel,
    bool? premiumUser,
    DateTime? endSubscriptionDate,
  }) {
    return User(
      id: id ?? _id,
      username: username ?? _username,
      email: email ?? _email,
      emailConfirmed: emailConfirmed ?? _emailConfirmed,
      googleLinked: googleLinked ?? _googleLinked,
      hasPassword: hasPassword ?? _hasPassword,
      favoriteGenres: favoriteGenres ?? _favoriteGenres,
      privacyLevel: privacyLevel ?? _privacyLevel,
      premiumUser: premiumUser ?? _premiumUser,
      endSubscriptionDate: endSubscriptionDate ?? _endSubscriptionDate,
    );
  }
}
