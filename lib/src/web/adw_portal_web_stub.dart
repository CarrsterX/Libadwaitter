typedef WebNotificationCallback = void Function(
  String id,
  String actionId,
  bool isClosed,
);

Future<Map<String, dynamic>> webOpenUri(String uri) async =>
    const {'status': 'unsupported'};

Future<Map<String, dynamic>> webShare({
  String? title,
  String? text,
  String? url,
}) async =>
    const {'status': 'unsupported'};

Future<Map<String, dynamic>> webRequestNotificationPermission() async =>
    const {'status': 'unsupported'};

Future<Map<String, dynamic>> webSendNotification({
  required String id,
  required String title,
  String? body,
  String? icon,
  required WebNotificationCallback onEvent,
}) async =>
    const {'status': 'unsupported'};

Future<Map<String, dynamic>> webWithdrawNotification(String id) async =>
    const {'status': 'unsupported'};

Future<Map<String, dynamic>> webOpenFiles({
  bool multiple = false,
  bool directory = false,
}) async =>
    const {'status': 'unsupported'};

String? webFileNameForUrl(String url) => null;

Future<Map<String, dynamic>> webSaveFileBytes({
  required String fileName,
  required List<int> bytes,
  String mimeType = 'application/octet-stream',
}) async =>
    const {'status': 'unsupported'};

Future<String?> webReadBlobAsText(
  String blobUrl, {
  bool revokeAfterRead = true,
}) async =>
    null;
