final class WorkerInvitePreview {
  const WorkerInvitePreview({
    required this.storeId,
    required this.storeName,
    required this.expiresAtUtc,
  });

  final String storeId;
  final String storeName;
  final DateTime expiresAtUtc;
}

final class WorkerJoinRequest {
  const WorkerJoinRequest({
    required this.inviteCode,
    required this.fullName,
    required this.email,
    required this.dni,
    required this.pin,
    this.roleLabel,
  });

  final String inviteCode;
  final String fullName;
  final String email;
  final String dni;
  final String pin;
  final String? roleLabel;
}

enum WorkerOnboardingIssue {
  invalidInvite,
  invalidFields,
  workerExists,
  emailExists,
  planLimitReached,
  connection,
  rateLimited,
  storage,
  unavailable,
}

final class WorkerOnboardingFailure implements Exception {
  const WorkerOnboardingFailure(this.issue, {this.fieldErrors = const {}});

  final WorkerOnboardingIssue issue;
  final Map<String, String> fieldErrors;
}

String? workerInviteCode(String input) {
  final text = input.trim();
  final uri = Uri.tryParse(text);
  final String? code;
  try {
    if (uri?.scheme == 'electrolink') {
      if (uri!.host != 'join' ||
          uri.userInfo.isNotEmpty ||
          uri.hasPort ||
          uri.path.isNotEmpty ||
          uri.hasFragment) {
        return null;
      }
      final values = uri.queryParametersAll['code'];
      code = values?.length == 1 ? values!.single : null;
    } else {
      code = text;
    }
  } on FormatException {
    return null;
  } on ArgumentError {
    return null;
  }
  final normalized = code?.trim().toUpperCase();
  return normalized != null &&
          RegExp(r'^EL-[A-Z0-9]{4}-[A-Z0-9]{4}$').hasMatch(normalized)
      ? normalized
      : null;
}
