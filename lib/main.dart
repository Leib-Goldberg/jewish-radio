import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:media_kit/media_kit.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  runApp(const FrumRadioApp());
}

/// ---------------------------------------------------------------
/// STATIONS - edit this list to add/remove stations.
/// If you know a station's official stream URL, put it in [streamUrl]
/// and it will be used directly. Otherwise the app looks the station
/// up in the free Radio Browser directory using [searches].
/// ---------------------------------------------------------------
class Station {
  final String name;
  final String description;
  final String? streamUrl;
  final List<String> searches;
  final String? countryCode;
  const Station(this.name, this.description,
      {this.streamUrl, this.searches = const [], this.countryCode});
}

const stations = <Station>[
  // Site: https://www.rlive.co.il/station/93fm
  Station('קול חי רדיו', 'חדשות, תורה ותוכניות למשפחה',
    streamUrl: 'https://live.kcm.fm/live-new',
      searches: ['קול חי', 'Kol Chai'], countryCode: 'IL'),
  // Site: https://kcm.fm/
  Station('קול חי מיוזיק', 'מוזיקה יהודית וחסידית ברציפות',
    streamUrl: 'https://live.kcm.fm/livemusic/hls.m3u8',
      searches: ['קול חי מיוזיק', 'Kol Chai Music'], countryCode: 'IL'),
  // Site: https://kol-barama.co.il/
  Station('קול ברמה', 'חדשות, תוכניות ותוכן יהודי',
    streamUrl: 'http://kb.cdnwz.net/kol_barama',
      searches: ['קול ברמה', 'Kol Barama'], countryCode: 'IL'),
  // Site: https://www.kol-play.co.il/
  Station('קול פליי', 'מוזיקה יהודית מכל הסגנונות',
    streamUrl: 'https://cdn.cybercdn.live/Kol_Barama/Music/icecast.audio',
      searches: ['קול פליי', 'Kol Play'], countryCode: 'IL'),
  // Site: https://jewishmusicstream.com/playing/
  Station('Jewish Music Stream', 'The best Jewish music, 24/6',
    // streamUrl: 'PASTE_DIRECT_STREAM_URL_HERE',
      searches: ['Jewish Music Stream']),
  // Site: https://toker.fm/
  Station('Toker', 'Jewish music and more',
    streamUrl: 'https://toker.fm/api/stream',
      searches: ['Toker']),
  // Site: https://www.chabad.org/multimedia/music_cdo/aid/3963654/jewish/Jewish-Music-App.htm
  Station('Chabad.org Jewish Music', 'Chassidic & Jewish music',
    // streamUrl: 'PASTE_DIRECT_STREAM_URL_HERE',
      searches: ['Chabad.org Jewish Music']),
];

class FrumRadioApp extends StatelessWidget {
  const FrumRadioApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'FrumRadio',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorSchemeSeed: const Color(0xFF1F4E9C),
          useMaterial3: true,
          brightness: Brightness.light,
        ),
        darkTheme: ThemeData(
          colorSchemeSeed: const Color(0xFF1F4E9C),
          useMaterial3: true,
          brightness: Brightness.dark,
        ),
        home: const RadioPage(),
      );
}

enum Status { idle, loading, playing, error }

class RadioPage extends StatefulWidget {
  const RadioPage({super.key});
  @override
  State<RadioPage> createState() => _RadioPageState();
}

class _RadioPageState extends State<RadioPage> {
  final Player _player = Player();
  final Map<String, String> _urlCache = {};
  static const int _maxReconnectAttempts = 3;
  static const Duration _reconnectDelay = Duration(seconds: 2);
  static const Duration _reconnectWatchdog = Duration(seconds: 10);
  int? _current;
  int _playRequestId = 0;
  int _reconnectAttempts = 0;
  Status _status = Status.idle;
  String _nowPlaying = '';
  bool _isStopping = false;
  bool _reconnectInProgress = false;
  Timer? _reconnectTimer;
  Timer? _reconnectWatchdogTimer;

  @override
  void initState() {
    super.initState();
    _listenForMetadata();
    _player.stream.error.listen((e) {
      if (mounted && _current != null) {
        _handlePlaybackError();
      }
    });
    _player.stream.playing.listen((p) {
      if (!mounted) return;
      if (p && _current != null) {
        _reconnectWatchdogTimer?.cancel();
        setState(() => _status = Status.playing);
      }
    });
  }

  /// Live "now playing" text sent by the station (ICY metadata).
  Future<void> _listenForMetadata() async {
    final p = _player.platform;
    if (p is! NativePlayer) return;
    await p.observeProperty('metadata', (String value) async {
      try {
        final map = jsonDecode(value) as Map<String, dynamic>;
        String title = '';
        map.forEach((k, v) {
          final key = k.toLowerCase();
          if (title.isEmpty && (key == 'icy-title' || key == 'title')) {
            title = v.toString();
          }
        });
        if (mounted) setState(() => _nowPlaying = title.trim());
      } catch (_) {}
    });
  }

  Future<String?> _resolve(Station s) async {
    if (s.streamUrl != null) return s.streamUrl;
    if (_urlCache.containsKey(s.name)) return _urlCache[s.name];
    for (final q in s.searches) {
      try {
        final uri = Uri.https(
          'de1.api.radio-browser.info',
          '/json/stations/search',
          {
            'name': q,
            'hidebroken': 'true',
            'order': 'votes',
            'reverse': 'true',
            'limit': '5',
            if (s.countryCode != null) 'countrycode': s.countryCode!,
          },
        );
        final r = await http
            .get(uri, headers: {'User-Agent': 'FrumRadio/1.0'})
            .timeout(const Duration(seconds: 10));
        final list = jsonDecode(r.body) as List;
        if (list.isNotEmpty) {
          final url = (list.first['url_resolved'] as String?) ?? '';
          if (url.isNotEmpty) {
            _urlCache[s.name] = url;
            return url;
          }
        }
      } catch (_) {}
    }
    return null;
  }

  Future<void> _onTap(int i) async {
    if (_isStopping || _status == Status.loading) return;
    if (_current == i && _status != Status.error) {
      await _stopPlayback();
      return;
    }
    final requestId = ++_playRequestId;
    _cancelReconnect();
    setState(() {
      _current = i;
      _status = Status.loading;
      _nowPlaying = '';
    });
    final url = await _resolve(stations[i]);
    if (!mounted || _current != i || requestId != _playRequestId) return;
    if (url == null) {
      setState(() => _status = Status.error);
      return;
    }
    final platform = _player.platform;
    if (platform is NativePlayer) {
      await platform.setProperty('demuxer-readahead-secs', '30');
      await platform.setProperty('network-timeout', '10');
    }
    await _player.open(Media(url));
  }

  void _handlePlaybackError() {
    if (!mounted ||
        _current == null ||
        _reconnectInProgress ||
        _reconnectAttempts >= _maxReconnectAttempts) {
      if (mounted && _current != null && !_reconnectInProgress) {
        setState(() => _status = Status.error);
      }
      return;
    }

    final requestId = _playRequestId;
    final stationIndex = _current!;
    _reconnectAttempts++;
    _reconnectInProgress = true;
    _reconnectWatchdogTimer?.cancel();
    setState(() => _status = Status.loading);
    _reconnectTimer = Timer(_reconnectDelay, () {
      _reconnect(requestId, stationIndex);
    });
  }

  Future<void> _reconnect(int requestId, int stationIndex) async {
    if (!mounted ||
        requestId != _playRequestId ||
        _current != stationIndex) {
      _reconnectInProgress = false;
      return;
    }

    try {
      await _player.stop();
      final url = await _resolve(stations[stationIndex]);
      if (!mounted ||
          requestId != _playRequestId ||
          _current != stationIndex) {
        _reconnectInProgress = false;
        return;
      }
      if (url == null) {
        _reconnectInProgress = false;
        setState(() => _status = Status.error);
        return;
      }

      final platform = _player.platform;
      if (platform is NativePlayer) {
        await platform.setProperty('demuxer-readahead-secs', '30');
        await platform.setProperty('network-timeout', '10');
      }
      await _player.open(Media(url));
      _reconnectInProgress = false;
      _reconnectWatchdogTimer = Timer(_reconnectWatchdog, () {
        if (mounted &&
            requestId == _playRequestId &&
            _current == stationIndex &&
            _status == Status.loading) {
          _handlePlaybackError();
        }
      });
    } catch (_) {
      _reconnectInProgress = false;
      if (mounted &&
          requestId == _playRequestId &&
          _current == stationIndex) {
        _handlePlaybackError();
      }
    }
  }

  void _cancelReconnect() {
    _reconnectTimer?.cancel();
    _reconnectWatchdogTimer?.cancel();
    _reconnectTimer = null;
    _reconnectWatchdogTimer = null;
    _reconnectAttempts = 0;
    _reconnectInProgress = false;
  }

  Future<void> _stopPlayback() async {
    if (_isStopping) return;
    ++_playRequestId;
    _cancelReconnect();
    setState(() => _isStopping = true);
    try {
      await _player.stop();
      if (!mounted) return;
      setState(() {
        _current = null;
        _status = Status.idle;
        _nowPlaying = '';
        _isStopping = false;
      });
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not stop playback: $error')),
        );
      }
    } finally {
      if (mounted && _isStopping) {
        setState(() => _isStopping = false);
      }
    }
  }

  @override
  void dispose() {
    _cancelReconnect();
    _player.dispose();
    super.dispose();
  }

  TextDirection _dir(String t) => RegExp(r'[\u0590-\u05FF]').hasMatch(t)
      ? TextDirection.rtl
      : TextDirection.ltr;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('FrumRadio'),
        actions: [
          TextButton.icon(
            onPressed: _isStopping ? null : _stopPlayback,
            icon: const Icon(Icons.stop_circle_outlined),
            label: const Text('Stop'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: stations.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (context, i) {
              final s = stations[i];
              final active = _current == i;
              final playing = active && _status == Status.playing;
              final loading = active && _status == Status.loading;
              final error = active && _status == Status.error;
              final disabled = _isStopping || _status == Status.loading;
              return Material(
                color: active ? cs.primaryContainer : cs.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: disabled ? null : () => _onTap(i),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 40,
                          height: 40,
                          child: loading
                              ? const Padding(
                                  padding: EdgeInsets.all(8),
                                  child: CircularProgressIndicator(
                                    strokeWidth: 3,
                                  ),
                                )
                              : Icon(
                                  error
                                      ? Icons.error_outline
                                      : (active
                                            ? Icons.stop_circle_outlined
                                            : Icons.play_circle_outline),
                                  size: 36,
                                  color: error ? cs.error : cs.primary,
                                ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                s.name,
                                textDirection: _dir(s.name),
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                s.description,
                                textDirection: _dir(s.description),
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              if (loading)
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    'Connecting to stream...',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall,
                                  ),
                                ),
                              if (error)
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    'Could not play this station. Tap to retry.',
                                    style: TextStyle(color: cs.error),
                                  ),
                                ),
                              if (playing && _nowPlaying.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: Text(
                                    _nowPlaying,
                                    textDirection: _dir(_nowPlaying),
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(fontWeight: FontWeight.w500),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
