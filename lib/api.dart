import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

typedef Json = Map<String, dynamic>;
const maxPhoto = 1000000;
const maxVideo = 20000000;
const maxAudio = 10000000;

class ApiError implements Exception {
  const ApiError(this.message, [this.status = 0]);
  final String message;
  final int status;
  @override
  String toString() => message;
}

String failureText(Object error) => error is ApiError
    ? error.message
    : 'Əməliyyat başa çatmadı. Yenidən yoxla.';

Uri parseEndpoint(String value) {
  final cleaned = value.trim().replaceFirst(RegExp(r'/+$'), '');
  final uri = Uri.tryParse(
    cleaned.contains('://') ? cleaned : 'https://$cleaned',
  );
  if (uri == null ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment ||
      !['https', 'http'].contains(uri.scheme)) {
    throw const ApiError('Server ünvanı düzgün deyil.');
  }
  final octets = uri.host.split('.').map(int.tryParse).toList();
  final local =
      uri.host == 'localhost' ||
      uri.host == '::1' ||
      (octets.length == 4 &&
          octets.every(
            (value) => value != null && value >= 0 && value <= 255,
          ) &&
          (octets.first == 10 ||
              octets.first == 127 ||
              octets.first == 192 && octets[1] == 168 ||
              octets.first == 172 && octets[1]! >= 16 && octets[1]! <= 31));
  if (uri.scheme == 'http' && !local) {
    throw const ApiError('İctimai server HTTPS ilə işləməlidir.');
  }
  return uri;
}

class Community extends ChangeNotifier {
  Community({http.Client? client, this.live = true})
    : _client = client ?? http.Client();

  static const _defaultEndpoint = String.fromEnvironment('CARCLUB_API_URL');
  static const _storage = FlutterSecureStorage();
  final http.Client _client;
  final bool live;
  final _eventBus = StreamController<Json>.broadcast();
  Stream<Json> get events => _eventBus.stream;
  http.Client? _eventClient;
  Timer? _eventRetry;
  bool liveConnected = false;
  bool _foreground = false;
  final push = ValueNotifier<Json?>(null);
  Uri? endpoint;
  Json? me;
  String? _token;
  String? _deviceToken;
  StreamSubscription<String>? _refreshPush;
  StreamSubscription<RemoteMessage>? _pushForeground;
  StreamSubscription<RemoteMessage>? _pushOpened;
  bool ready = false;
  bool firebaseReady = false;

  Map<String, String> get headers => {
    if (_token != null) 'Authorization': 'Bearer $_token',
  };
  String get endpointLabel => endpoint?.toString() ?? _defaultEndpoint;
  String get self => me?['id'] as String? ?? '';
  String get _key => 'avtoicma.session.${endpoint?.toString() ?? ''}';

  Future<void> restore() async {
    try {
      final preferences = SharedPreferencesAsync();
      final saved =
          await preferences.getString('avtoicma.endpoint') ?? _defaultEndpoint;
      if (saved.isEmpty) return;
      endpoint = parseEndpoint(saved);
      _token = await _storage.read(key: _key);
      if (_token != null) {
        me = await object('GET', '/me');
        unawaited(enablePush(request: false));
      }
    } catch (_) {
      _token = null;
    } finally {
      ready = true;
      notifyListeners();
    }
  }

  Uri uri(String path, [Map<String, String>? query]) {
    final origin = endpoint;
    if (origin == null) {
      throw const ApiError('Əvvəlcə server ünvanını daxil et.');
    }
    return origin.replace(path: origin.path + path, queryParameters: query);
  }

  Future<void> setup(String value) async {
    final address = parseEndpoint(value);
    final health = address.replace(path: '${address.path}/health');
    try {
      final response = await _client
          .get(health)
          .timeout(const Duration(seconds: 7));
      if (response.statusCode != 200 ||
          (jsonDecode(response.body) as Json)['status'] != 'ok') {
        throw const ApiError('Bu ünvanda Avtoİcma serveri tapılmadı.');
      }
    } on ApiError {
      rethrow;
    } catch (_) {
      throw const ApiError(
        'Serverə qoşulmaq olmadı. Ünvanı və şəbəkəni yoxla.',
      );
    }
    if (endpoint != address && _token != null) {
      await signOut();
    }
    endpoint = address;
    await SharedPreferencesAsync().setString(
      'avtoicma.endpoint',
      address.toString(),
    );
    notifyListeners();
  }

  Future<void> authenticate({
    required bool register,
    required String first,
    required String last,
    required String password,
  }) async {
    final body = await object(
      'POST',
      register ? '/auth/register' : '/auth/login',
      data: {'firstName': first, 'lastName': last, 'password': password},
    );
    _token = body['token'] as String;
    await _storage.write(key: _key, value: _token!);
    me = body['user'] as Json;
    notifyListeners();
    unawaited(enablePush(request: false));
  }

  Future<void> updateMe(Json values) async {
    me = await object('PATCH', '/me', data: values);
    notifyListeners();
  }

  Future<void> signOut() async {
    if (_token != null) {
      try {
        await object('POST', '/auth/logout', data: {'device': _deviceToken});
      } catch (_) {}
    }
    await _forget();
  }

  Future<void> _forget() async {
    setForeground(false);
    _token = null;
    _deviceToken = null;
    firebaseReady = false;
    me = null;
    push.value = null;
    await _refreshPush?.cancel();
    await _pushForeground?.cancel();
    await _pushOpened?.cancel();
    _refreshPush = null;
    _pushForeground = null;
    _pushOpened = null;
    await _storage.delete(key: _key);
    notifyListeners();
  }

  Future<dynamic> request(
    String method,
    String path, {
    Json? data,
    Map<String, String>? query,
  }) async {
    final request = http.Request(method, uri(path, query))
      ..followRedirects = false
      ..headers.addAll(headers);
    if (data != null) {
      request.headers['Content-Type'] = 'application/json; charset=utf-8';
      request.bodyBytes = utf8.encode(jsonEncode(data));
    }
    final response = await _send(request);
    return _decode(response, path);
  }

  Future<http.Response> _send(http.BaseRequest request) async {
    try {
      final streamed = await _client
          .send(request)
          .timeout(const Duration(seconds: 35));
      return await http.Response.fromStream(streamed)
          .timeout(const Duration(seconds: 35));
    } on Exception {
      throw const ApiError('Serverlə əlaqə kəsildi. Şəbəkəni yoxla.');
    }
  }

  Future<dynamic> _decode(http.Response response, String path) async {
    if (response.statusCode == 401 &&
        _token != null &&
        !path.startsWith('/auth/')) {
      await _forget();
    }
    dynamic body;
    try {
      body = jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {}
    if (response.statusCode < 200 ||
        response.statusCode >= 300 ||
        body == null) {
      final message = body is Json ? body['error'] as String? : null;
      throw ApiError(
        message ?? 'Server sorğunu qəbul etmədi.',
        response.statusCode,
      );
    }
    return body;
  }

  Future<Json> object(String method, String path, {Json? data}) async =>
      await request(method, path, data: data) as Json;
  Future<List<Json>> list(String path, {Map<String, String>? query}) async =>
      (await request('GET', path, query: query) as List).cast<Json>();

  Future<String> upload(Uint8List bytes, String type) async {
    final post = http.Request('POST', uri('/media'))
      ..followRedirects = false
      ..headers.addAll({...headers, 'Content-Type': type})
      ..bodyBytes = bytes;
    final response = await _send(post);
    final result = await _decode(response, '/media') as Json;
    return result['id'] as String;
  }

  Uri media(String id) => uri('/media/$id');
  Future<Uint8List> download(String id) async {
    final call = http.Request('GET', media(id))
      ..followRedirects = false
      ..headers.addAll(headers);
    final response = await _send(call);
    if (response.statusCode != 200) throw const ApiError('Fayl açıla bilmədi.');
    return response.bodyBytes;
  }

  void setForeground(bool value) {
    _foreground = value;
    if (!value) {
      _eventRetry?.cancel();
      _eventClient?.close();
      _eventClient = null;
      liveConnected = false;
    } else if (live && _token != null && _eventClient == null) {
      unawaited(_connect());
    }
  }

  Future<void> _connect() async {
    if (!_foreground || _token == null || _eventClient != null) return;
    final client = http.Client();
    _eventClient = client;
    try {
      final request = http.Request('GET', uri('/events'))
        ..followRedirects = false
        ..headers.addAll({...headers, 'Accept': 'text/event-stream'});
      final response = await client
          .send(request)
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200 || _eventClient != client) return;
      liveConnected = true;
      final lines = response.stream
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .timeout(const Duration(seconds: 29));
      await for (final line in lines) {
        if (_eventClient != client) break;
        if (line.startsWith('data: ')) {
          final event = jsonDecode(line.substring(6));
          if (event is Json && !_eventBus.isClosed) _eventBus.add(event);
        }
      }
    } catch (_) {
      // Open screens fall back to their normal refresh interval.
    } finally {
      client.close();
      if (_eventClient == client) {
        _eventClient = null;
        liveConnected = false;
        if (_foreground && _token != null) {
          _eventRetry = Timer(
            const Duration(seconds: 2),
            () => unawaited(_connect()),
          );
        }
      }
    }
  }

  Future<void> enablePush({required bool request}) async {
    if (_token == null) return;
    const project = String.fromEnvironment('FCM_PROJECT_ID');
    const commonApiKey = String.fromEnvironment('FCM_API_KEY');
    const androidApiKey = String.fromEnvironment(
      'FCM_ANDROID_API_KEY',
      defaultValue: commonApiKey,
    );
    const iosApiKey = String.fromEnvironment(
      'FCM_IOS_API_KEY',
      defaultValue: commonApiKey,
    );
    final apiKey = defaultTargetPlatform == TargetPlatform.iOS
        ? iosApiKey
        : androidApiKey;
    const sender = String.fromEnvironment('FCM_SENDER_ID');
    const androidApp = String.fromEnvironment('FCM_ANDROID_APP_ID');
    const iosApp = String.fromEnvironment('FCM_IOS_APP_ID');
    final appId = defaultTargetPlatform == TargetPlatform.iOS
        ? iosApp
        : androidApp;
    if ([project, apiKey, sender, appId].any((value) => value.isEmpty)) {
      if (request) {
        throw const ApiError(
          'Klub bildirişləri tətbiqdə görünür. Telefon bildirişləri bu buraxılışda sazlanmayıb.',
        );
      }
      return;
    }
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: FirebaseOptions(
            apiKey: apiKey,
            appId: appId,
            messagingSenderId: sender,
            projectId: project,
            iosBundleId: 'az.avtoicma.carclubapp',
          ),
        );
      }
      final messaging = FirebaseMessaging.instance;
      NotificationSettings settings = await messaging.getNotificationSettings();
      if (request &&
          settings.authorizationStatus != AuthorizationStatus.authorized) {
        settings = await messaging.requestPermission();
      }
      if (settings.authorizationStatus != AuthorizationStatus.authorized &&
          settings.authorizationStatus != AuthorizationStatus.provisional) {
        return;
      }
      // The server sends Firebase HTTP v1 notifications to registration tokens.
      // ignore: deprecated_member_use
      final device = await messaging.getToken();
      if (device != null && _token != null) await _registerDevice(device);
      // ignore: deprecated_member_use
      _refreshPush ??= messaging.onTokenRefresh.listen((token) {
        if (_token != null) {
          unawaited(_registerDevice(token).catchError((Object _) {}));
        }
      });
      _pushForeground ??= FirebaseMessaging.onMessage.listen(_handlePush);
      _pushOpened ??= FirebaseMessaging.onMessageOpenedApp.listen(_handlePush);
      final initial = await messaging.getInitialMessage();
      if (initial != null) _handlePush(initial);
      firebaseReady = true;
    } catch (_) {
      if (request) {
        throw const ApiError('Telefon bildirişlərini aktivləşdirmək olmadı.');
      }
    }
  }

  Future<void> _registerDevice(String value) async {
    await object('POST', '/devices', data: {'token': value});
    _deviceToken = value;
  }

  void _handlePush(RemoteMessage message) {
    push.value = {
      ...message.data,
      'title': message.notification?.title,
      'body': message.notification?.body,
    };
  }

  @override
  void dispose() {
    unawaited(_refreshPush?.cancel());
    unawaited(_pushForeground?.cancel());
    unawaited(_pushOpened?.cancel());
    setForeground(false);
    unawaited(_eventBus.close());
    _client.close();
    push.dispose();
    super.dispose();
  }
}
