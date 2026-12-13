class ApiPath {
  static const String authLogin = '/auth/login';
  static const String authGoogleLogin = '/auth/google-login';
  static const String authLogout = '/auth/logout';
  static const String authPasswordReset = '/auth/reset-password';
  static const String authPasswordForgot = '/auth/forgot-password';
  static const String authRegister = '/auth/register';
  static const String authEmailConfirm = '/auth/confirm-email';

  static const String users = "/users";
  static const String userMe = '$users/me';
  static const String userPasswordUpdate = '$userMe/password';
  static const String userUsernameUpdate = '$userMe/username';
  static const String userEmailUpdate = '$userMe/email';
  static const String userFavoriteGenreUpdate = '$userMe/favorite-genres';
  static const String userPrivacyUpdate = '$userMe/privacy';
  static const String userConfirmationEmailSend = '$userMe/send-confirmation-email';
  static const String userSubscription = '$userMe/subscription';
  static const String userGoogleLink = '$userMe/google';
  static String usersGet(String userId) => '$users/$userId';

  static const String rooms = '/rooms';
  static String roomsGet(String roomId) => '$rooms/$roomId';
  static String roomsTrackManage(String roomId) => '$rooms/$roomId/queue';
  static String roomsPrivatize(String roomId) => '$rooms/$roomId/privatize';
  static String roomsPublish(String roomId) => '$rooms/$roomId/publish';
  static String roomsLicenceDisable(String roomId) => '$rooms/$roomId/disable-license';
  static String roomsLicenceEnable(String roomId) => '$rooms/$roomId/enable-license';
  static String roomsInvite(String roomId, String inviteeId) => '$rooms/$roomId/invite/$inviteeId';
  static String roomsDelegate(String roomId) => '$rooms/$roomId/delegate';
  static String roomsWebSocket(String roomId) => '$rooms/$roomId/ws';

  static const String music = "/music";
  static String musicSearchTrack(String encodedQuery) => '$music/search/$encodedQuery';
  static String musicTrackStream(String trackId) => '$music/track/$trackId/stream-url';

  static const String friends = "/friends";

  static String friendsDelete(String friendId) => '$friends/$friendId';
  static String friendsInviteAccept(String friendId) => '$friends/$friendId/accept'; 
  static String friendsInviteReject(String friendId) => '$friends/$friendId/reject'; 

  static const String invitations = '/me/invitations';
  static String invitationsAccept(String invitationId) => '$invitations/$invitationId/accept';
  static String invitationsReject(String invitationId) => '$invitations/$invitationId/reject';

}