// Voice chat between the players of a room.
//
// Audio travels directly between devices over WebRTC, one connection per pair
// of players (at most six for a full table). The devices find each other by
// exchanging small signalling messages on a Supabase Realtime broadcast
// channel named after the room; nothing is stored on the server.
//
// Only public STUN servers are configured. Two players who are both behind
// strict mobile-carrier NATs may fail to connect; fixing that needs a TURN
// relay, which costs money to run.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:supabase/supabase.dart';

import '../config.dart' as config;

enum VoiceStatus { off, connecting, on }

abstract class VoiceChat extends ChangeNotifier {
  VoiceStatus get status;
  bool get muted;

  /// Player ids we currently have a live audio connection with.
  Set<String> get connectedPeers;

  /// Player ids that have joined the voice chat (connected or still connecting).
  Set<String> get presentPeers;

  /// A message to show the player when joining failed, e.g. microphone refused.
  String? get error;

  Future<void> join(String roomCode, String myId);
  Future<void> leave();
  void toggleMute();
}

const _iceServers = {
  'iceServers': [
    {
      'urls': ['stun:stun.l.google.com:19302', 'stun:stun1.l.google.com:19302'],
    },
  ],
  'sdpSemantics': 'unified-plan',
};

class _Peer {
  final RTCPeerConnection pc;
  final List<RTCIceCandidate> queued = [];
  bool remoteSet = false;
  bool connected = false;
  RTCVideoRenderer? renderer; // web only: the element that plays the audio
  _Peer(this.pc);
}

class WebRtcVoiceChat extends VoiceChat {
  SupabaseClient? _sb;
  RealtimeChannel? _channel;
  MediaStream? _local;
  String? _me;
  final Map<String, _Peer> _peers = {};
  VoiceStatus _status = VoiceStatus.off;
  bool _muted = false;
  String? _error;
  int _session = 0; // bumps on every join/leave so late callbacks can be ignored

  @override
  VoiceStatus get status => _status;
  @override
  bool get muted => _muted;
  @override
  String? get error => _error;
  @override
  Set<String> get presentPeers => _peers.keys.toSet();
  @override
  Set<String> get connectedPeers => {
    for (final e in _peers.entries)
      if (e.value.connected) e.key,
  };

  @override
  Future<void> join(String roomCode, String myId) async {
    if (_status != VoiceStatus.off) return;
    final session = ++_session;
    _me = myId;
    _error = null;
    _status = VoiceStatus.connecting;
    notifyListeners();
    try {
      _local = await navigator.mediaDevices.getUserMedia({
        'audio': {'echoCancellation': true, 'noiseSuppression': true, 'autoGainControl': true},
        'video': false,
      });
    } catch (_) {
      if (session != _session) return;
      _error = 'Could not use the microphone. Please allow microphone access and try again.';
      _status = VoiceStatus.off;
      notifyListeners();
      return;
    }
    if (session != _session) {
      await _stopLocal();
      return;
    }
    _applyMute();
    final sb = _sb ??= SupabaseClient(config.supabaseUrl, config.supabaseAnonKey);
    _channel = sb
        .channel('voice:$roomCode')
        .onBroadcast(event: 'sig', callback: (payload) => _onSignal(session, payload))
        .subscribe((status, error) {
          if (session != _session) return;
          if (status == RealtimeSubscribeStatus.subscribed) {
            _status = VoiceStatus.on;
            notifyListeners();
            _send({'kind': 'hello'});
          } else if (status == RealtimeSubscribeStatus.channelError || status == RealtimeSubscribeStatus.timedOut) {
            _error = 'Could not connect the voice chat. Please try again.';
            leave();
          }
        });
  }

  void _send(Map<String, dynamic> msg) {
    final ch = _channel;
    if (ch == null) return;
    unawaited(
      ch.sendBroadcastMessage(event: 'sig', payload: {...msg, 'from': _me}).catchError((_) => ChannelResponse.error),
    );
  }

  Future<void> _onSignal(int session, Map<String, dynamic> raw) async {
    if (session != _session) return;
    // Depending on the client version the message is the payload or wraps it.
    final inner = raw['payload'];
    final msg = inner is Map ? Map<String, dynamic>.from(inner) : raw;
    final from = msg['from'];
    final to = msg['to'];
    if (from is! String || from == _me) return;
    if (to != null && to != _me) return;
    try {
      switch (msg['kind']) {
        case 'hello':
          if (_peers.containsKey(from)) {
            if (to != null) return;
            // They restarted: drop the stale connection and start again.
            await _removePeer(from);
          }
          // The player with the lower id makes the call, so only one side does.
          if (_me!.compareTo(from) < 0) {
            await _call(session, from);
          } else if (to == null) {
            _send({'kind': 'hello', 'to': from});
          }
        case 'offer':
          await _removePeer(from);
          final peer = await _createPeer(session, from);
          if (peer == null) return;
          await peer.pc.setRemoteDescription(RTCSessionDescription(msg['sdp'] as String, 'offer'));
          await _flushCandidates(peer);
          final answer = await peer.pc.createAnswer();
          await peer.pc.setLocalDescription(answer);
          _send({'kind': 'answer', 'to': from, 'sdp': answer.sdp});
        case 'answer':
          final peer = _peers[from];
          if (peer == null || peer.remoteSet) return;
          await peer.pc.setRemoteDescription(RTCSessionDescription(msg['sdp'] as String, 'answer'));
          await _flushCandidates(peer);
        case 'ice':
          final peer = _peers[from];
          if (peer == null) return;
          final c = RTCIceCandidate(msg['candidate'] as String?, msg['mid'] as String?, (msg['line'] as num?)?.toInt());
          if (peer.remoteSet) {
            await peer.pc.addCandidate(c);
          } else {
            peer.queued.add(c);
          }
        case 'bye':
          await _removePeer(from);
      }
    } catch (_) {
      // A malformed or late message from one peer must not take the chat down.
    }
  }

  Future<void> _flushCandidates(_Peer peer) async {
    peer.remoteSet = true;
    for (final c in peer.queued) {
      await peer.pc.addCandidate(c);
    }
    peer.queued.clear();
  }

  Future<void> _call(int session, String id) async {
    final peer = await _createPeer(session, id);
    if (peer == null) return;
    final offer = await peer.pc.createOffer({'offerToReceiveAudio': true});
    await peer.pc.setLocalDescription(offer);
    _send({'kind': 'offer', 'to': id, 'sdp': offer.sdp});
  }

  Future<_Peer?> _createPeer(int session, String id) async {
    final pc = await createPeerConnection(_iceServers);
    if (session != _session) {
      await pc.close();
      return null;
    }
    final peer = _Peer(pc);
    _peers[id] = peer;
    final local = _local;
    if (local != null) {
      for (final track in local.getAudioTracks()) {
        await pc.addTrack(track, local);
      }
    }
    pc.onIceCandidate = (c) {
      if (session != _session || c.candidate == null) return;
      _send({'kind': 'ice', 'to': id, 'candidate': c.candidate, 'mid': c.sdpMid, 'line': c.sdpMLineIndex});
    };
    pc.onTrack = (event) async {
      // Native platforms play remote audio by themselves. A browser needs the
      // stream attached to a media element, which the renderer provides.
      if (!kIsWeb || event.streams.isEmpty || _peers[id] != peer) return;
      final renderer = peer.renderer ??= RTCVideoRenderer();
      await renderer.initialize();
      renderer.srcObject = event.streams.first;
    };
    pc.onConnectionState = (state) {
      if (_peers[id] != peer) return;
      final up = state == RTCPeerConnectionState.RTCPeerConnectionStateConnected;
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
          state == RTCPeerConnectionState.RTCPeerConnectionStateClosed) {
        unawaited(_removePeer(id));
        return;
      }
      if (peer.connected != up) {
        peer.connected = up;
        notifyListeners();
      }
    };
    notifyListeners();
    return peer;
  }

  Future<void> _removePeer(String id) async {
    final peer = _peers.remove(id);
    if (peer == null) return;
    notifyListeners();
    try {
      peer.renderer?.srcObject = null;
      await peer.renderer?.dispose();
      await peer.pc.close();
    } catch (_) {}
  }

  void _applyMute() {
    for (final t in _local?.getAudioTracks() ?? const <MediaStreamTrack>[]) {
      t.enabled = !_muted;
    }
  }

  @override
  void toggleMute() {
    _muted = !_muted;
    _applyMute();
    notifyListeners();
  }

  Future<void> _stopLocal() async {
    final local = _local;
    _local = null;
    if (local == null) return;
    try {
      for (final t in local.getTracks()) {
        await t.stop();
      }
      await local.dispose();
    } catch (_) {}
  }

  @override
  Future<void> leave() async {
    if (_status == VoiceStatus.off && _channel == null) return;
    _send({'kind': 'bye'});
    _session++;
    _status = VoiceStatus.off;
    _muted = false;
    final ch = _channel;
    _channel = null;
    for (final id in _peers.keys.toList()) {
      await _removePeer(id);
    }
    await _stopLocal();
    if (ch != null) {
      try {
        await _sb?.removeChannel(ch);
      } catch (_) {}
    }
    notifyListeners();
  }

  @override
  void dispose() {
    unawaited(leave().then((_) => _sb?.dispose()));
    super.dispose();
  }
}
