import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:avet/data/countries.dart';
import 'package:avet/data/home_cities.dart';
import 'package:avet/data/sub_name.dart';
import 'package:avet/state/broken.dart';
import 'package:avet/state/slow_auto.dart';
import 'package:avet/config/config_builder.dart';
import 'package:avet/config/networks.dart';
import 'package:avet/config/rule_lists.dart';
import 'package:avet/config/rules.dart';
import 'package:avet/routing/abroad.dart';
import 'package:avet/core/control.dart';
import 'package:avet/data/app_names.dart';
import 'package:avet/data/dns_servers.dart';
import 'package:avet/data/flows.dart';
import 'package:avet/platform/window_chrome.dart';
import 'package:avet/state/diag.dart';
import 'package:avet/data/history.dart';
import 'package:avet/data/server_name.dart';
import 'package:avet/routing/games.dart';
import 'package:avet/routing/routing.dart';
import 'package:avet/subscription/fetch.dart';
import 'package:avet/subscription/links.dart';
import 'package:avet/ui/toast.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

part 'engine_speed.dart';
part 'engine_backup.dart';

const _vpn = MethodChannel('avet/vpn');

enum Phase { off, connecting, on }

/// The rules the user turned on (kept in rules.json).
/// The palette lost raspberry, coral, pink and amber ('accentV' 4, the wine reds came in): they go to the nearest left.
/// The garnet (3) and the bordeaux (5) are no longer offered: who had them has the nearest red of the list
/// (the ruby, the burgundy).
int _visibleAccent(int v) => switch (v) {
  3 => 2,
  5 => 4,
  // the gold goes to the yellow, the cornflower and the cobalt to the blue, the lavender to the violet
  9 => 10,
  17 || 19 => 18,
  22 => 21,
  _ => v,
};

int _accentV4(int v) {
  const map = [0, 1, 2, 2, 1, 2, 7, 8, 9, 9, 10];
  return v >= 0 && v < map.length ? map[v] : v;
}

class RuleSettings {
  const RuleSettings({
    this.adLevel = 0,
    this.phishing = false,
    this.miners = false,
    this.siteGroups = false,
    this.aiGroup = false,
    this.routingList = true,
    this.land = '',
    this.landOff = const [],
    this.landAsked = '',
    this.landOn = true,
    this.blockedOnly = true,
    this.global = false,
    this.sharing = false,
    this.games = false,
    this.pcAutostart = false,
    this.gameFiles = const [],
    this.superLight = false,
    this.tintIcon = true,
    this.theme = 0,
    this.slowMs = 400,
    this.slowMsLte = 500,
    this.pingTimeout = 10,
    this.pingTimeoutLte = 10,
    this.dnsAuto = true,
    this.aiWifi = const [],
    this.aiLte = const [],
    this.appMode = 0,
    this.apps = const [],
    this.europeOnly = false,
    this.cisOnly = true,
    this.adAllow = const [],
    this.siteTol = 150,
    this.pingUrl = '',
    this.autoStart = true,
    this.lightLook = false,
    this.subHours = 6,
    this.subLimit = 300,
    this.mtu = 0,
    this.dots = true,
    this.softAccent = false,
    this.sandM3 = true,
    this.miniLook = 0,
    this.hidden = const ['BY', 'RU', 'EU', 'SO'],
    this.hiddenLte = const ['RU', 'KZ', 'BY'],
    this.hiddenSpare = const ['RU', 'BY', 'KZ'],
    this.pinned = const [],
    this.onlyPinned = false,
    this.automation = false,
    this.automationKey = '',
    this.boot = true,
    // (a new install: Sand with Material 3 and no accent; the other looks keep the author's own)
    this.accent = 36,
    this.paperTone = 2,
    this.dns = 6,
    this.stack = 'mixed',
    this.strict = true,
    this.fragment = false,
    this.chain = '',
    this.fewHopsWifi = false,
    this.fewHopsLte = false,
    this.pingEvery = 3,
    this.autoTol = 100,
    this.autoTolLte = 50,
    this.sleepWifi = true,
    this.sleepLte = true,
    this.sleepCount = 15,
    this.sleepCountLte = 5,
    this.depth = 0,
    this.bg = 2,
    this.looks = const {
      0: [3, 0, 2],
      1: [3, 34, 5],
      2: [3, 11, 2],
      3: [0, 18, 2],
    },
    this.habit = 2,
    this.priorityWifi = 100,
    this.priorityLte = 150,
    this.ipv6 = 0,
    this.mux = false,
    this.muxProtocol = 0,
    this.muxStreams = 4,
    this.muxPadding = false,
    this.directDns = '',
    this.excludeCidrs = const [],
    this.sharePass = '',
    this.strategy = 3,
    this.homeServer = false,
    this.customApps = const [],
    this.removedServices = const [],
    this.siteOrder = const [],
    this.userSites = const [],
    this.siteGroupsLte = false,
    this.sitesSeen = false,
    this.fewPolls = false,
    this.noMain = true,
    this.strategyLte = 3,
    this.pingOnOpen = true,
    this.homeSites = const [
      'instagram',
      'whatsapp',
      'telegram',
      'youtube',
      'claude',
      'chatgpt',
    ],
    this.logLevel = 'warn',
    this.haptics = true,
    this.notifyInfo = true,
    this.nightMode = false,
    this.homePause = false,
    this.memoryMb = 500,
    this.sharePort = 12334,
    this.dnsCustom = '',
    this.homes = const [],
    this.ipCheck = true,
    this.byNetwork = true,
    this.digits = 0,
    this.fontScale = 1.0,
    this.textWeight = 1,
    this.textFont = 7,
    this.style = 4,
    this.pingHttp = true,
    this.groupsOff = const [],
    this.restDirect = true,
  });

  final int adLevel;
  final bool phishing;
  final bool miners;
  final bool siteGroups;
  final bool aiGroup;
  final bool routingList;
  final bool blockedOnly;

  /// everything through the VPN, the routing list and the bypass off
  final bool global;

  /// the phone's VPN given to other devices on the network (a proxy port open on the LAN)
  final bool sharing;

  /// the computer's game mode: game programs and games go direct (not with [global])
  final bool games;

  /// the computer: AVET starts with Windows (a task of the scheduler)
  final bool pcAutostart;

  /// the games the player added to it, by their files
  final List<String> gameFiles;

  /// the plain screen: only the essentials
  final bool superLight;

  /// the launcher icon takes the colour of the accent (one of the icon aliases of the manifest is shown)
  final bool tintIcon;

  /// the look: 0 as the system's, 1 light, 2 dark
  final int theme;

  /// the delay from which a service's scale turns red
  final int slowMs;

  /// the same for mobile data (a ping this slow turns red there)
  final int slowMsLte;

  /// how long a server may take to answer (a test, a connection), in seconds, by network: past it the server counts as
  /// unreachable; a slow mobile network (a car's modem) needs a long one
  final int pingTimeout;
  final int pingTimeoutLte;

  /// the DNS server is chosen by the best answer at every connection
  final bool dnsAuto;

  /// the countries the AI group takes its server from, the main one first (by network); empty: by ping
  final List<String> aiWifi;
  final List<String> aiLte;

  /// apps by package: 0 not used, 1 these go direct (bypass the VPN), 2 only these go through the VPN
  final int appMode;
  final List<String> apps;

  /// only the servers of Europe / of the world without Russia and Belarus (the whitelist ones for mobile data stay)
  final bool europeOnly;
  final bool cisOnly;

  /// domains the ad blocking never touches
  final List<String> adAllow;

  /// how much slower a service's server may get before the group changes it (ms)
  final int siteTol;

  /// the page the ping is measured against ('' the default)
  final String pingUrl;

  /// connect when the app opens
  final bool autoStart;

  /// no sliding of the pages and no waves: the lighter look
  final bool lightLook;

  /// the subscriptions are loaded again every so many hours (0: never)
  final int subHours;

  /// the most servers of one subscription the app works with (0: all). A public list of six thousand servers made the
  /// screen's thread busy for minutes at every poll and start; the countries are kept, a few of each.
  final int subLimit;

  /// the tunnel's packet size (0: the default)
  final int mtu;

  /// the pattern of dots on the sheet
  final bool dots;

  /// the accent in its softer shade (Atlas): less saturated, a touch nearer the middle in lightness
  final bool softAccent;

  /// Material 3 Expressive tonal finish for the Sand style (flat matte layers, connected buttons, floating dock)
  final bool sandM3;

  /// the look of AVET Mini (its own list of sheets and accents; 0 the glass)
  final int miniLook;

  /// the countries (codes) whose servers are not used
  final List<String> hidden;

  /// the same for mobile data (LTE): countries whose whitelist servers are not used
  final List<String> hiddenLte;

  /// mobile data's spare countries switched off: the ordinary servers of these countries are not taken when no
  /// whitelist server answers ([hiddenLte] is for the whitelist ones of a country, this for its ordinary ones)
  final List<String> hiddenSpare;

  /// the servers the user pinned/starred (long press or star in the list): Auto keeps them awake and tested
  final List<String> pinned;

  /// restrict Auto groups strictly to starred servers (falls back to all network servers if none match)
  final bool onlyPinned;

  /// allow external broadcast intents (Samsung Modes & Routines, Tasker, MacroDroid) to control VPN
  final bool automation;

  /// per-install secret token checked in VpnAutomationReceiver (`extra "key"`)
  final String automationKey;

  /// connect when the phone has started (the last config is kept for it)
  final bool boot;

  /// the accent colour (an index of the palette) and the tone of the sheet
  final int accent;
  final int paperTone;

  /// the DNS the tunnel asks through the VPN: 0 Google, 1 Cloudflare, 2 Yandex
  final int dns;

  /// the tunnel's network stack (mixed, system, gvisor) and whether its routes are strict
  final String stack;
  final bool strict;

  /// the TLS hello cut in pieces (against filters that read it)
  final bool fragment;

  /// a server the others connect through (a chain: phone, this server, the exit server); '' none
  final String chain;

  /// the fewer-hops mode: the chain is not used, every server is reached directly
  /// Fewer hops, by network: the server in use is held until another is faster by [fewHopsWifiMs] (400) or
  /// [fewHopsLteMs] (600) ms, and the servers are checked rarely
  final bool fewHopsWifi;
  final bool fewHopsLte;
  static const fewHopsWifiMs = 400;
  static const fewHopsLteMs = 600;
  bool fewHopsOf(bool lte) => lte ? fewHopsLte : fewHopsWifi;

  /// the servers are measured again every so many minutes; Auto changes the server when another is faster by [autoTol] ms
  final int pingEvery;
  final int autoTol;

  /// the same for mobile data
  final int autoTolLte;

  /// the smart choice lets the servers outside the best ones sleep (by network), and how many it keeps awake
  final bool sleepWifi;
  final bool sleepLte;
  final int sleepCount;

  /// how many servers stay awake on mobile data ([sleepCount] is for Wi-Fi): each network has its own
  final int sleepCountLte;
  int sleepCountOf(bool lte) => lte ? sleepCountLte : sleepCount;

  /// the volume of the blocks: 0 flat, 1 relief, 2 glass with the accent's glow
  final int depth;

  /// the sheet behind the pages: 0 the look's own, then the ones of the Background setting (ui/backdrops.dart)
  final int bg;

  /// What every look keeps of its own (style number: volume, accent, sheet): the settings above hold the look in use, and the
  /// others wait here until their look is chosen again.
  final Map<int, List<int>> looks;

  /// Where each look begins: volume (0 flat, 1 relief, 3 Liquid; 2 was glass and is gone), accent (a place in Palette.accents:
  /// burgundy, icy, lime) and the sheet (Backdrops: 3 sunset, 5 mosaic, 2 the theme's own). Every look begins with Liquid.
  static const presets = <int, List<int>>{
    0: [3, 0, 2],
    1: [3, 15, 2],
    2: [3, 11, 2],
    3: [0, 18, 2],
    4: [0, 36, 2],
  };

  /// "The world without Russia and Belarus": those two switched off (or back on) in the lists of both networks.
  RuleSettings withoutCis(bool on) {
    const cis = ['RU', 'BY'];
    List<String> set(List<String> list) => on
        ? [
            ...list,
            for (final c in cis)
              if (!list.contains(c)) c,
          ]
        : [
            for (final c in list)
              if (!cis.contains(c)) c,
          ];
    return copyWith(
      cisOnly: on,
      europeOnly: on ? false : null,
      hidden: set(hidden),
      hiddenLte: set(hiddenLte),
      hiddenSpare: set(hiddenSpare),
    );
  }

  /// A subscription's lists with Russia and Belarus [on] (switched off) or not, as [withoutCis] makes the general ones.
  (List<String>, List<String>, List<String>) withoutCisOf(SubInfo sub) {
    const cis = ['RU', 'BY'];
    List<String> set(List<String> list) => cisOnly
        ? [
            ...list,
            for (final c in cis)
              if (!list.contains(c)) c,
          ]
        : [
            for (final c in list)
              if (!cis.contains(c)) c,
          ];
    return (
      set(sub.offKept(this)),
      set(sub.offLteKept(this)),
      set(sub.offSpareKept(this)),
    );
  }

  /// Whether Russia and Belarus are off on both networks (whitelist and spare servers alike).
  bool get cisOff => const ['RU', 'BY'].every(
    (c) =>
        hidden.contains(c) && hiddenLte.contains(c) && hiddenSpare.contains(c),
  );

  /// These settings with the look [to] in use: what the look in use has is put away, and the look [to] has what it had, or
  /// what it begins with.
  RuleSettings switchedTo(int to) {
    if (to == style) return this;
    final kept = {
      ...looks,
      style: [depth, accent, bg],
    };
    final next = kept[to] ?? presets[to]!;
    return copyWith(
      style: to,
      depth: next[0],
      accent: next[1],
      bg: next[2],
      looks: kept,
    );
  }

  /// Every look at its beginning, the one in use too (the figures of Dot Matrix in the grotesk).
  RuleSettings withPresets() {
    final p = presets[style] ?? presets[0]!;
    return copyWith(
      depth: p[0],
      accent: p[1],
      bg: p[2],
      digits: style == 0 ? 0 : null,
      looks: {
        for (final e in presets.entries)
          if (e.key != style) e.key: e.value,
      },
    );
  }

  /// the self-learning of the smart choice: 0 off, 1 weak, 2 medium, 3 strong (the most points the habit for a country can
  /// give: 6, 12, 18)
  final int habit;
  int get habitPoints => const [0, 6, 12, 18][habit.clamp(0, 3)];

  /// the main subscription's servers are preferred: others have to be faster by this many ms (0: no preference)
  final int priorityWifi;
  final int priorityLte;

  /// IPv6: 0 off (IPv4 only), 1 on, 2 IPv6 first, 3 IPv6 only
  final int ipv6;

  /// multiplexing of the servers' connections: the protocol (0 h2mux, 1 smux, 2 yamux), streams, padding
  final bool mux;
  final int muxProtocol;
  final int muxStreams;
  final bool muxPadding;

  /// the DNS server for what goes direct (an address; empty: the phone's own)
  final String directDns;

  /// subnets excluded from the TUN interface (`route_exclude_address`)
  final List<String> excludeCidrs;

  /// the password of the shared proxy (empty: open to the network)
  final String sharePass;

  /// how Auto picks: 0 the lowest delay, 1 quick to react (checks every minute, changes for a small gain), 2 steady (rare changes)
  final int strategy;

  /// the Server mode: the user's own WireGuard server carries what its address list covers, the rest goes direct
  final bool homeServer;

  /// apps the user gave a server group of their own (package names)
  final List<String> customApps;
  final List<String> removedServices;

  /// User-defined order of the multi-server applications.
  final List<String> siteOrder;

  /// sites routed by hand: [{'d': domain, 'vpn': bool}]
  final List<Map<String, Object?>> userSites;

  /// the multi-server mode on mobile data (its own switch; [siteGroups] is Wi-Fi's)
  final bool siteGroupsLte;

  /// the multi-server mode has been on once (on either network): it is set up, only switched off now
  final bool sitesSeen;

  /// fewer polls (the simple mode's second switch): the core, the ping, the connections and the multi-servers are
  /// asked half as often or less, the servers are checked twice as rarely
  final bool fewPolls;

  /// no subscription is the main one: none is preferred over the others (the first is only the first in the list)
  final bool noMain;

  /// the polls are rare: [fewPolls] or Superlight
  bool get rarePolls => fewPolls || superLight;

  /// the same for mobile data (its network is less steady: checks come often and a better server is taken soon)
  final int strategyLte;

  /// the servers are measured when the app is opened
  final bool pingOnOpen;

  /// the services shown (and measured) on the home screen, by key, up to six
  final List<String> homeSites;

  /// how much the core writes in its journal
  final String logLevel;

  /// a tick on the finger's choices (the bar, the swipes) and the notification's second line
  final bool haptics;
  final bool notifyInfo;

  /// the night mode of the economy group: the app dims and stops what is not needed from the evening; the IP of the exit is checked after a connect
  final bool nightMode;

  /// at home (a known router) the VPN rests; away it comes back by itself
  final bool homePause;

  /// the core is held to a memory limit (it restarts rather than eats the phone's memory); the port of the proxy given to other devices; a DNS server of the user's own
  final int memoryMb;
  final int sharePort;
  final String dnsCustom;
  final List<String> homes;
  final bool ipCheck;

  /// on mobile data only the whitelist servers, on Wi-Fi the others (off: all servers on both)
  final bool byNetwork;

  /// how the figures are drawn (an index of DigitStyle) and the scale of the text
  final int digits;
  final double fontScale;

  /// how heavy the text of the home screen and the tabs is: 0 thinner, 1 as made, 2 heavier
  final int textWeight;

  /// the face of the text of the home screen and the tabs (a place in [Palette.textFonts]; 7 Golos Text, the default)
  final int textFont;

  /// the look of the home screen and the panel: 0 Dot Matrix, 1 Mosaic
  final int style;

  /// the ping asked by HTTP (no TLS: a lower figure) instead of HTTPS
  final bool pingHttp;

  /// the routing list's groups the user switched off, and what the rest of the traffic does
  final List<String> groupsOff;
  final bool restDirect;

  /// the country the user says they are in when it is not Russia (two letters; '': in Russia): everything goes direct
  /// then, and the Russian apps, banks and sites go through a server in Russia
  final String land;

  /// the parts of that (see [Abroad.parts]) the user switched off
  final List<String> landOff;

  /// the country of the phone's network the home screen's offer to change the routes was answered for
  final String landAsked;

  /// the routes made for that country (switched off: the usual ones, as in Russia)
  final bool landOn;

  /// abroad, where the internet is open: everything direct, the Russian things through Russia
  bool get away =>
      landOn && land.isNotEmpty && !closedCountries.containsKey(land);

  /// abroad, where it is closed: everything through the VPN
  bool get shut => landOn && closedCountries.containsKey(land);

  /// Whether Russia has to stay among the countries in use: the routes of another country go through it.
  bool get needsRussia => landKey.isNotEmpty;

  /// A list of countries switched off, without Russia while it is needed.
  List<String> withRussia(List<String> off) => needsRussia
      ? [
          for (final c in off)
            if (c != 'RU') c,
        ]
      : off;

  /// what of this the tunnel is made by: another value, another config
  String get landKey => away
      ? 'away'
      : shut
      ? land
      : '';

  RuleSettings copyWith({
    String? land,
    List<String>? landOff,
    String? landAsked,
    bool? landOn,
    int? adLevel,
    bool? phishing,
    bool? miners,
    bool? siteGroups,
    bool? aiGroup,
    bool? routingList,
    bool? blockedOnly,
    bool? global,
    bool? sharing,
    bool? games,
    bool? pcAutostart,
    List<String>? gameFiles,
    bool? superLight,
    bool? tintIcon,
    int? theme,
    int? slowMs,
    int? slowMsLte,
    int? pingTimeout,
    int? pingTimeoutLte,
    bool? dnsAuto,
    List<String>? aiWifi,
    List<String>? aiLte,
    int? appMode,
    List<String>? apps,
    bool? europeOnly,
    bool? cisOnly,
    List<String>? adAllow,
    int? siteTol,
    String? pingUrl,
    bool? autoStart,
    bool? lightLook,
    int? subHours,
    int? subLimit,
    int? mtu,
    bool? dots,
    bool? softAccent,
    bool? sandM3,
    int? miniLook,
    List<String>? hidden,
    List<String>? hiddenLte,
    List<String>? hiddenSpare,
    List<String>? pinned,
    bool? onlyPinned,
    bool? automation,
    String? automationKey,
    bool? boot,
    int? accent,
    int? paperTone,
    int? dns,
    String? stack,
    bool? strict,
    bool? fragment,
    String? chain,
    bool? fewHopsWifi,
    bool? fewHopsLte,
    int? pingEvery,
    int? autoTol,
    int? autoTolLte,
    bool? sleepWifi,
    bool? sleepLte,
    int? sleepCount,
    int? sleepCountLte,
    int? depth,
    int? bg,
    Map<int, List<int>>? looks,
    int? habit,
    int? priorityWifi,
    int? priorityLte,
    int? ipv6,
    bool? mux,
    int? muxProtocol,
    int? muxStreams,
    bool? muxPadding,
    String? directDns,
    List<String>? excludeCidrs,
    String? sharePass,
    int? strategy,
    bool? homeServer,
    List<String>? customApps,
    List<String>? removedServices,
    List<String>? siteOrder,
    List<Map<String, Object?>>? userSites,
    bool? siteGroupsLte,
    bool? sitesSeen,
    bool? fewPolls,
    bool? noMain,
    int? strategyLte,
    bool? pingOnOpen,
    List<String>? homeSites,
    String? logLevel,
    bool? haptics,
    bool? notifyInfo,
    bool? nightMode,
    bool? homePause,
    int? memoryMb,
    int? sharePort,
    String? dnsCustom,
    List<String>? homes,
    bool? ipCheck,
    bool? byNetwork,
    int? digits,
    double? fontScale,
    int? textWeight,
    int? textFont,
    int? style,
    bool? pingHttp,
    List<String>? groupsOff,
    bool? restDirect,
  }) => RuleSettings(
    adLevel: adLevel ?? this.adLevel,
    phishing: phishing ?? this.phishing,
    miners: miners ?? this.miners,
    siteGroups: siteGroups ?? this.siteGroups,
    aiGroup: aiGroup ?? this.aiGroup,
    routingList: routingList ?? this.routingList,
    blockedOnly: blockedOnly ?? this.blockedOnly,
    global: global ?? this.global,
    sharing: sharing ?? this.sharing,
    games: games ?? this.games,
    pcAutostart: pcAutostart ?? this.pcAutostart,
    gameFiles: gameFiles ?? this.gameFiles,
    superLight: superLight ?? this.superLight,
    tintIcon: tintIcon ?? this.tintIcon,
    theme: theme ?? this.theme,
    slowMs: slowMs ?? this.slowMs,
    slowMsLte: slowMsLte ?? this.slowMsLte,
    pingTimeout: pingTimeout ?? this.pingTimeout,
    pingTimeoutLte: pingTimeoutLte ?? this.pingTimeoutLte,
    dnsAuto: dnsAuto ?? this.dnsAuto,
    aiWifi: aiWifi ?? this.aiWifi,
    aiLte: aiLte ?? this.aiLte,
    appMode: appMode ?? this.appMode,
    apps: apps ?? this.apps,
    europeOnly: europeOnly ?? this.europeOnly,
    cisOnly: cisOnly ?? this.cisOnly,
    adAllow: adAllow ?? this.adAllow,
    siteTol: siteTol ?? this.siteTol,
    pingUrl: pingUrl ?? this.pingUrl,
    autoStart: autoStart ?? this.autoStart,
    lightLook: lightLook ?? this.lightLook,
    subHours: subHours ?? this.subHours,
    subLimit: subLimit ?? this.subLimit,
    mtu: mtu ?? this.mtu,
    dots: dots ?? this.dots,
    softAccent: softAccent ?? this.softAccent,
    sandM3: sandM3 ?? this.sandM3,
    miniLook: miniLook ?? this.miniLook,
    hidden: hidden ?? this.hidden,
    hiddenLte: hiddenLte ?? this.hiddenLte,
    hiddenSpare: hiddenSpare ?? this.hiddenSpare,
    pinned: pinned ?? this.pinned,
    onlyPinned: onlyPinned ?? this.onlyPinned,
    automation: automation ?? this.automation,
    automationKey: automationKey ?? this.automationKey,
    boot: boot ?? this.boot,
    accent: accent ?? this.accent,
    paperTone: paperTone ?? this.paperTone,
    dns: dns ?? this.dns,
    stack: stack ?? this.stack,
    strict: strict ?? this.strict,
    fragment: fragment ?? this.fragment,
    chain: chain ?? this.chain,
    fewHopsWifi: fewHopsWifi ?? this.fewHopsWifi,
    fewHopsLte: fewHopsLte ?? this.fewHopsLte,
    pingEvery: pingEvery ?? this.pingEvery,
    autoTol: autoTol ?? this.autoTol,
    autoTolLte: autoTolLte ?? this.autoTolLte,
    sleepWifi: sleepWifi ?? this.sleepWifi,
    sleepLte: sleepLte ?? this.sleepLte,
    sleepCount: sleepCount ?? this.sleepCount,
    sleepCountLte: sleepCountLte ?? this.sleepCountLte,
    depth: depth ?? this.depth,
    bg: bg ?? this.bg,
    looks: looks ?? this.looks,
    habit: habit ?? this.habit,
    priorityWifi: priorityWifi ?? this.priorityWifi,
    priorityLte: priorityLte ?? this.priorityLte,
    ipv6: ipv6 ?? this.ipv6,
    mux: mux ?? this.mux,
    muxProtocol: muxProtocol ?? this.muxProtocol,
    muxStreams: muxStreams ?? this.muxStreams,
    muxPadding: muxPadding ?? this.muxPadding,
    directDns: directDns ?? this.directDns,
    excludeCidrs: excludeCidrs ?? this.excludeCidrs,
    sharePass: sharePass ?? this.sharePass,
    strategy: strategy ?? this.strategy,
    homeServer: homeServer ?? this.homeServer,
    customApps: customApps ?? this.customApps,
    removedServices: removedServices ?? this.removedServices,
    siteOrder: siteOrder ?? this.siteOrder,
    userSites: userSites ?? this.userSites,
    siteGroupsLte: siteGroupsLte ?? this.siteGroupsLte,
    fewPolls: fewPolls ?? this.fewPolls,
    noMain: noMain ?? this.noMain,
    sitesSeen:
        sitesSeen ??
        (this.sitesSeen ||
            (siteGroups ?? this.siteGroups) ||
            (siteGroupsLte ?? this.siteGroupsLte)),
    strategyLte: strategyLte ?? this.strategyLte,
    pingOnOpen: pingOnOpen ?? this.pingOnOpen,
    homeSites: homeSites ?? this.homeSites,
    logLevel: logLevel ?? this.logLevel,
    haptics: haptics ?? this.haptics,
    notifyInfo: notifyInfo ?? this.notifyInfo,
    nightMode: nightMode ?? this.nightMode,
    homePause: homePause ?? this.homePause,
    memoryMb: memoryMb ?? this.memoryMb,
    sharePort: sharePort ?? this.sharePort,
    dnsCustom: dnsCustom ?? this.dnsCustom,
    homes: homes ?? this.homes,
    ipCheck: ipCheck ?? this.ipCheck,
    byNetwork: byNetwork ?? this.byNetwork,
    digits: digits ?? this.digits,
    fontScale: fontScale ?? this.fontScale,
    textWeight: textWeight ?? this.textWeight,
    textFont: textFont ?? this.textFont,
    style: style ?? this.style,
    pingHttp: pingHttp ?? this.pingHttp,
    groupsOff: groupsOff ?? this.groupsOff,
    restDirect: restDirect ?? this.restDirect,
    land: land ?? this.land,
    landOff: landOff ?? this.landOff,
    landAsked: landAsked ?? this.landAsked,
    landOn: landOn ?? this.landOn,
  );

  RuleOptions get options => RuleOptions(
    adBlockLevel: adLevel,
    blockPhishing: phishing,
    blockMiners: miners,
    adBlockAllow: adAllow,
    siteGroups: siteGroups,
    siteGroupsLte: siteGroupsLte,
    siteGroupsTolerance: siteTol,
    siteKeys: [
      for (final s in services)
        if (!removedServices.contains(s.key)) s.key,
    ],
    excludedSiteKeys: removedServices,
    customApps: customApps,
    userSites: [
      for (final u in userSites) (domain: '${u['d']}', vpn: u['vpn'] != false),
    ],
    aiGroup: aiGroup,
    aiWifi: aiWifi,
    aiMobile: aiLte,
    sleepWifi: strategy == 3 && sleepWifi,
    sleepLte: strategyLte == 3 && sleepLte,
    rarePolls: rarePolls,
  );

  Map<String, Object?> toJson() => {
    'ad': adLevel,
    'phishing': phishing,
    'miners': miners,
    'sites': siteGroups,
    'ai': aiGroup,
    'list': routingList,
    'blockedOnly': blockedOnly,
    'global': global,
    'sharing': sharing,
    'games': games,
    'pcAutostart': pcAutostart,
    'gameFiles': gameFiles,
    'superLight': superLight,
    'tintIcon': tintIcon,
    'theme': theme,
    'slowMs': slowMs,
    'slowMsLte': slowMsLte,
    'pingTimeout': pingTimeout,
    'pingTimeoutLte': pingTimeoutLte,
    'dnsAuto': dnsAuto,
    'aiWifi': aiWifi,
    'aiLte': aiLte,
    'appMode': appMode,
    'apps': apps,
    'europeOnly': europeOnly,
    'cisOnly': cisOnly,
    'adAllow': adAllow,
    'siteTol': siteTol,
    'pingUrl': pingUrl,
    'autoStart': autoStart,
    'lightLook': lightLook,
    'subHours': subHours,
    'subLimit': subLimit,
    'mtu': mtu,
    'dots': dots,
    'softAccent': softAccent,
    'sandM3': sandM3,
    'miniLook': miniLook,
    'hidden': hidden,
    'hiddenLte': hiddenLte,
    'hiddenSpare': hiddenSpare,
    'regionV': 2,
    'pinned': pinned,
    'onlyPinned': onlyPinned,
    'automation': automation,
    'automationKey': automationKey,
    'boot': boot,
    'accent': accent,
    'accentV': 4,
    'paperTone': paperTone,
    'dns': dns,
    'dnsList': 2,
    'stack': stack,
    'strict': strict,
    'fragment': fragment,
    'chain': chain,
    'fewHopsWifi': fewHopsWifi,
    'fewHopsLte': fewHopsLte,
    'pingEvery': pingEvery,
    'autoTol': autoTol,
    'autoTolLte': autoTolLte,
    'sleepWifi': sleepWifi,
    'sleepLte': sleepLte,
    'sleepCount': sleepCount,
    'sleepCountLte': sleepCountLte,
    'depth': depth,
    'depthV': 2,
    'bg': bg,
    'looks': {for (final e in looks.entries) '${e.key}': e.value},
    'lookV': 1,
    'bgV': 5,
    'habit': habit,
    'priorityWifi': priorityWifi,
    'priorityLte': priorityLte,
    'ipv6': ipv6,
    'mux': mux,
    'muxProtocol': muxProtocol,
    'muxStreams': muxStreams,
    'muxPadding': muxPadding,
    'directDns': directDns,
    'excludeCidrs': excludeCidrs,
    'sharePass': sharePass,
    'strategy': strategy,
    'homeServer': homeServer,
    'customApps': customApps,
    'removedServices': removedServices,
    'siteOrder': siteOrder,
    'userSites': userSites,
    'sitesLte': siteGroupsLte,
    'sitesSeen': sitesSeen || siteGroups || siteGroupsLte,
    'fewPolls': fewPolls,
    'noMain': noMain,
    'strategyLte': strategyLte,
    'pingOnOpen': pingOnOpen,
    'homeSites': homeSites,
    'logLevel': logLevel,
    'haptics': haptics,
    'notifyInfo': notifyInfo,
    'nightMode': nightMode,
    'homePause': homePause,
    'memoryMb': memoryMb,
    'sharePort': sharePort,
    'dnsCustom': dnsCustom,
    'homes': homes,
    'ipCheck': ipCheck,
    'byNetwork': byNetwork,
    'digits': digits,
    'fontScaleV3': fontScale,
    'textWeightV2': textWeight,
    'textFont': textFont,
    'style': style,
    'pingHttp': pingHttp,
    'groupsOff': groupsOff,
    'restDirect': restDirect,
    'land': land,
    'landOff': landOff,
    'landAsked': landAsked,
    'landOn': landOn,
  };

  /// Reads the settings; a file that has no looks yet (an older one, or none) begins every look from its preset.
  static RuleSettings fromJson(Map<dynamic, dynamic> r) {
    final s = _read(r);
    return r['lookV'] == 1 ? s : s.withPresets();
  }

  static RuleSettings _read(Map<dynamic, dynamic> r) => RuleSettings(
    adLevel: r['ad'] as int? ?? 0,
    phishing: r['phishing'] == true,
    miners: r['miners'] == true,
    siteGroups: r['sites'] == true,
    aiGroup: r['ai'] == true,
    routingList: r['list'] != false,
    blockedOnly: r['blockedOnly'] == true,
    global: r['global'] == true,
    sharing: r['sharing'] == true,
    games: r['games'] == true,
    pcAutostart: r['pcAutostart'] == true,
    gameFiles: [for (final f in r['gameFiles'] as List? ?? const []) '$f'],
    superLight: r['superLight'] == true,
    tintIcon: r['tintIcon'] != false,
    theme: r['theme'] as int? ?? 0,
    slowMs: r['slowMs'] as int? ?? 250,
    slowMsLte: r['slowMsLte'] as int? ?? 500,
    pingTimeout: r['pingTimeout'] as int? ?? 10,
    pingTimeoutLte: r['pingTimeoutLte'] as int? ?? 60,
    dnsAuto: r['dnsAuto'] == true,
    aiWifi: [for (final a in (r['aiWifi'] as List? ?? const [])) '$a'],
    aiLte: [for (final a in (r['aiLte'] as List? ?? const [])) '$a'],
    appMode: r['appMode'] as int? ?? 0,
    apps: [for (final a in (r['apps'] as List? ?? const [])) '$a'],
    europeOnly: r['europeOnly'] == true,
    cisOnly: r['cisOnly'] != false,
    adAllow: [for (final a in (r['adAllow'] as List? ?? const [])) '$a'],
    siteTol: r['siteTol'] as int? ?? 80,
    pingUrl: r['pingUrl'] as String? ?? '',
    autoStart: r['autoStart'] == true,
    lightLook: r['lightLook'] == true,
    subHours: r['subHours'] as int? ?? 0,
    subLimit: r['subLimit'] as int? ?? 300,
    mtu: r['mtu'] as int? ?? 0,
    dots: r['dots'] != false,
    softAccent: r['softAccent'] == true,
    sandM3: r['sandM3'] == true,
    miniLook: (r['miniLook'] as int? ?? 0).clamp(0, 9),
    // (before 'regionV' 2 "without Russia and Belarus" took them out over the countries' switches, on Wi-Fi and on mobile
    // data alike: on Wi-Fi it is the switches now, so they are switched off there as they were)
    hidden: [
      for (final a in (r['hidden'] as List? ?? const [])) '$a',
      if (r['regionV'] != 2 && r['cisOnly'] != false)
        for (final c in const ['RU', 'BY'])
          if (!(r['hidden'] as List? ?? const []).contains(c)) c,
    ],
    hiddenLte: [for (final a in (r['hiddenLte'] as List? ?? const [])) '$a'],
    // (one list was for both kinds before: the spare ones begin as it was)
    hiddenSpare: [
      for (final a
          in (r['hiddenSpare'] as List? ?? r['hiddenLte'] as List? ?? const []))
        '$a',
    ],
    pinned: [for (final a in (r['pinned'] as List? ?? const [])) '$a'],
    onlyPinned: r['onlyPinned'] == true,
    automation: r['automation'] == true,
    automationKey: '${r['automationKey'] ?? ''}',
    boot: r['boot'] == true,
    // the palette was changed twice ('accentV' 3 is the list now): a colour of an older list goes to the same or the
    // nearest of the new
    accent: _visibleAccent(() {
      final v = r['accent'] as int? ?? -1;
      final ver = r['accentV'] as int? ?? 1;
      if (ver >= 4 || v < 0) return v;
      if (ver >= 3) return _accentV4(v);
      const v1 = [
        0,
        6,
        8,
        10,
        11,
        12,
        14,
        18,
        20,
        21,
        5,
        16,
        13,
        22,
        7,
        3,
        9,
        23,
      ];
      const v2 = [
        0,
        1,
        2,
        3,
        2,
        4,
        18,
        16,
        18,
        19,
        17,
        15,
        16,
        19,
        20,
        16,
        19,
        23,
      ];
      final map = ver == 2 ? v2 : v1;
      return _accentV4(v < map.length ? map[v] : v);
    }()),
    paperTone: r['paperTone'] as int? ?? 0,
    dns: r['dnsList'] == 2
        ? r['dns'] as int? ?? 0
        : dnsFromOldList(r['dns'] as int? ?? 0),
    stack: r['stack'] as String? ?? 'mixed',
    strict: r['strict'] != false,
    fragment: r['fragment'] == true,
    chain: r['chain'] as String? ?? '',
    // the single switch of before is both of them
    fewHopsWifi: r['fewHopsWifi'] == true || r['fewHops'] == true,
    fewHopsLte: r['fewHopsLte'] == true || r['fewHops'] == true,
    pingEvery: r['pingEvery'] as int? ?? 3,
    autoTol: r['autoTol'] as int? ?? 50,
    autoTolLte: r['autoTolLte'] as int? ?? (r['autoTol'] as int? ?? 50),
    sleepWifi: r['sleepWifi'] != false,
    sleepLte: r['sleepLte'] != false,
    sleepCount: r['sleepCount'] as int? ?? 10,
    // (the count was one for both networks: mobile data starts from it)
    sleepCountLte:
        r['sleepCountLte'] as int? ?? (r['sleepCount'] as int? ?? 10),
    // (before 'depthV' 2 the volumes were relief and glass: the old relief is gone, the old glass is the relief now)
    // (the glass volume (2) is gone: whoever had it has Liquid now)
    depth: r['depthV'] == 2
        ? switch ((r['depth'] as int? ?? 0).clamp(0, 3)) {
            2 => 3,
            final d => d,
          }
        : (r['depth'] as int? ?? 0) > 0
        ? 1
        : 0,
    // (the backgrounds were listed three times before; 'bgV' 4 is now: aurora, topography, the theme's own. Older lists:
    // 1 the theme's own, aurora, mesh, orbs, topography, mesh with grain, live aurora; 2 live aurora, aurora, topography,
    // mesh with grain; 3 live aurora, aurora, live topography, topography)
    habit: (r['habit'] as int? ?? 2).clamp(0, 3),
    bg: () {
      // (nothing stored: the theme's own sheet)
      if (r['bg'] == null) return 2;
      final v = r['bg'] as int? ?? 0;
      final ver = r['bgV'] as int? ?? 1;
      if (ver >= 5) return v.clamp(0, 6);
      if (ver == 4) {
        // (the ball is gone: aurora instead; sunset and pulse moved up)
        const moved = [0, 1, 2, 0, 3, 4];
        return v >= 0 && v < moved.length ? moved[v] : 0;
      }
      var n = v;
      if (ver < 2) {
        const first = [0, 1, 3, 0, 2, 3, 0];
        n = v >= 0 && v < first.length ? first[v] : 0;
      }
      if (ver < 3) {
        const second = [0, 1, 3, 0];
        n = n >= 0 && n < second.length ? second[n] : 0;
      }
      const third = [0, 0, 1, 1];
      return n >= 0 && n < third.length ? third[n] : 0;
    }(),
    looks: {
      for (final e in ((r['looks'] as Map?) ?? const {}).entries)
        if (int.tryParse('${e.key}') != null && e.value is List)
          int.parse('${e.key}'): [
            for (final (k, v) in (e.value as List).indexed)
              k == 1 ? _visibleAccent((v as num).toInt()) : (v as num).toInt(),
          ],
    },
    priorityWifi: r['priorityWifi'] as int? ?? 100,
    priorityLte: r['priorityLte'] as int? ?? 150,
    ipv6: r['ipv6'] as int? ?? 0,
    mux: r['mux'] == true,
    muxProtocol: r['muxProtocol'] as int? ?? 0,
    muxStreams: r['muxStreams'] as int? ?? 4,
    muxPadding: r['muxPadding'] == true,
    directDns: r['directDns'] as String? ?? '',
    excludeCidrs: [
      for (final c in (r['excludeCidrs'] as List? ?? const [])) '$c',
    ],
    sharePass: r['sharePass'] as String? ?? '',
    strategy: (r['strategy'] as int? ?? 2).clamp(0, 3),
    homeServer: r['homeServer'] == true,
    customApps: [for (final a in (r['customApps'] as List? ?? const [])) '$a'],
    removedServices: [
      for (final a in (r['removedServices'] as List? ?? const [])) '$a',
    ],
    siteOrder: [for (final a in (r['siteOrder'] as List? ?? const [])) '$a'],
    userSites: [
      for (final u in (r['userSites'] as List? ?? const []))
        if (u is Map && '${u['d']}'.isNotEmpty)
          {'d': '${u['d']}', 'vpn': u['vpn'] != false},
    ],
    // a stored single switch (before there were two) holds for mobile data too
    siteGroupsLte: r.containsKey('sitesLte')
        ? r['sitesLte'] == true
        : r['sites'] == true,
    fewPolls: r['fewPolls'] == true,
    noMain: r['noMain'] == true,
    sitesSeen:
        r['sitesSeen'] == true || r['sites'] == true || r['sitesLte'] == true,
    strategyLte: (r['strategyLte'] as int? ?? 1).clamp(0, 3),
    pingOnOpen: r['pingOnOpen'] == true,
    homeSites: r['homeSites'] is List
        ? [for (final a in r['homeSites'] as List) '$a']
        : const [
            'instagram',
            'whatsapp',
            'telegram',
            'youtube',
            'claude',
            'chatgpt',
          ],
    logLevel: r['logLevel'] as String? ?? 'warn',
    haptics: r['haptics'] != false,
    notifyInfo: r['notifyInfo'] != false,
    nightMode: r['nightMode'] == true,
    homePause: r['homePause'] == true,
    // the limit of the core's memory in MB (0: none); a stored on/off switch of before becomes 500 or none
    memoryMb: r['memoryMb'] is int
        ? (r['memoryMb'] as int > 0 && r['memoryMb'] as int < 300
              ? 450
              : r['memoryMb'] as int)
        : (r['memoryLimit'] == false ? 0 : 450),
    sharePort: r['sharePort'] as int? ?? 12334,
    dnsCustom: r['dnsCustom'] as String? ?? '',
    homes: [for (final a in (r['homes'] as List? ?? const [])) '$a'],
    ipCheck: r['ipCheck'] == true,
    byNetwork: r['byNetwork'] != false,
    digits: r['digits'] as int? ?? 0,
    // (the weights moved a step: what was "thinner" is "as made" now, the old "as made" is "heavier")
    textWeight: r['textWeightV2'] is int
        ? (r['textWeightV2'] as int).clamp(0, 2)
        : (r['textWeight'] is int
              ? ((r['textWeight'] as int) + 1).clamp(0, 2)
              : 1),
    textFont: (r['textFont'] as int? ?? 7).clamp(0, 7),
    // 100% is now what 85% used to be: a stored old value is moved to the same look (90% of before is 100% now)
    // (and 100% is now what 105% was: a stored value is moved to the same look, 105% of before is 100% now)
    fontScale: r['fontScaleV3'] is num
        ? (r['fontScaleV3'] as num).toDouble()
        : ((() {
            final v2 = r['fontScaleV2'] is num
                ? (r['fontScaleV2'] as num).toDouble()
                : (r['fontScale'] is num
                      ? (((r['fontScale'] as num).toDouble() - .05) / .85 * 20)
                                .round() /
                            20
                      : 1.05);
            return (v2 / 1.05 * 20).round() / 20;
          })()).clamp(.8, 1.25),
    style: r['style'] as int? ?? 0,
    pingHttp: r['pingHttp'] != false,
    groupsOff: [for (final a in (r['groupsOff'] as List? ?? const [])) '$a'],
    restDirect: r['restDirect'] == true,
    land: r['land'] as String? ?? '',
    landOff: [for (final a in (r['landOff'] as List? ?? const [])) '$a'],
    landAsked: r['landAsked'] as String? ?? '',
    landOn: r['landOn'] != false,
  );
}

/// One subscription kept: its link, the provider's name for it, when it ends and the body it gave last.
class SubInfo {
  SubInfo(
    this.url, {
    this.title,
    this.expire,
    this.body = '',
    this.at = 0,
    this.custom,
    this.enabled = true,
    this.used = 0,
    this.total = 0,
    this.hours = 0,
    this.web = '',
    this.support = '',
    this.agent = '',
    List<String>? bs,
    this.spares,
    this.off,
    this.offLte,
    this.offSpare,
  }) : bs = bs ?? [];

  /// its countries switched off: on Wi-Fi, mobile data's whitelist ones, mobile data's spare ones (null: as the
  /// general lists were before the switches became each subscription's own)
  List<String>? off;
  List<String>? offLte;
  List<String>? offSpare;

  /// whether its ordinary servers are spare ones on mobile data (null: as it goes, off when it has whitelist servers
  /// of its own, on when it has none)
  bool? spares;

  /// the countries (two letters) the user marked as whitelist ones in this subscription: their servers go to mobile
  /// data as the whitelist ones, whatever the provider calls them
  final List<String> bs;

  /// how often it is loaded again, in hours (0: as the general setting says)
  int hours;

  /// the provider's site and its support page (from its headers)
  String web;
  String support;

  /// the client name that got its servers last time: asked first (a provider that refuses the others)
  String agent;

  /// off: its servers are not used
  bool enabled;

  /// the traffic used and the plan's total (bytes)
  int used;
  int total;

  /// the name the user gave it (it wins over the provider's)
  String? custom;

  /// when it was loaded (ms since the epoch)
  int at;

  final String url;
  String? title;
  DateTime? expire;
  String body;

  /// what the subscription is called: the provider's name, else the site it comes from
  /// Known providers by the host of the link: their own name, not the plan's label ("Доступ 104Д").
  static const _providers = {'accessgate.link': 'Sigma'};

  String get _host {
    final h = Uri.tryParse(url)?.host ?? '';
    for (final e in _providers.entries) {
      if (h == e.key || h.endsWith('.${e.key}')) return e.value;
    }
    return '';
  }

  String get name => (custom != null && custom!.isNotEmpty)
      ? custom!
      : (_host.isNotEmpty
            ? _host
            : title != null && title!.isNotEmpty
            ? title!
            : _siteName);

  /// the name of a subscription that tells nothing of itself: its site; for a file in a repository on GitHub, the repository's
  /// owner ("raw" said nothing, and was what the header showed)
  String get _siteName {
    final uri = Uri.tryParse(url);
    final host = uri?.host ?? '';
    if (host == 'raw.githubusercontent.com' &&
        (uri?.pathSegments.isNotEmpty ?? false)) {
      return uri!.pathSegments.first;
    }
    return host;
  }

  Map<String, Object?> toJson() => {
    'url': url,
    'title': title,
    'expire': expire?.millisecondsSinceEpoch,
    'body': body,
    'at': at,
    'custom': custom,
    'enabled': enabled,
    'used': used,
    'total': total,
    'hours': hours,
    'web': web,
    'support': support,
    'agent': agent,
    'bs': bs,
    'spares': spares,
    'off': off,
    'offLte': offLte,
    'offSpare': offSpare,
  };

  static SubInfo fromJson(Map<dynamic, dynamic> j) => SubInfo(
    '${j['url']}',
    title: j['title'] as String?,
    expire: j['expire'] is int
        ? DateTime.fromMillisecondsSinceEpoch(j['expire'] as int)
        : null,
    body: '${j['body'] ?? ''}',
    at: j['at'] as int? ?? 0,
    custom: j['custom'] as String?,
    enabled: j['enabled'] != false,
    used: j['used'] as int? ?? 0,
    total: j['total'] as int? ?? 0,
    hours: j['hours'] as int? ?? 0,
    web: '${j['web'] ?? ''}',
    support: '${j['support'] ?? ''}',
    agent: '${j['agent'] ?? ''}',
    bs: [for (final c in (j['bs'] as List? ?? const [])) '$c'],
    spares: j['spares'] as bool?,
    off: (j['off'] as List?)?.map((c) => '$c').toList(),
    offLte: (j['offLte'] as List?)?.map((c) => '$c').toList(),
    offSpare: (j['offSpare'] as List?)?.map((c) => '$c').toList(),
  );

  /// The same subscription at another address (the provider moved it): all the rest kept.
  SubInfo movedTo(String other) => SubInfo(
    other,
    title: title,
    expire: expire,
    body: body,
    at: at,
    custom: custom,
    enabled: enabled,
    used: used,
    total: total,
    hours: hours,
    web: web,
    support: support,
    agent: agent,
    bs: [...bs],
    spares: spares,
    off: off == null ? null : [...off!],
    offLte: offLte == null ? null : [...offLte!],
    offSpare: offSpare == null ? null : [...offSpare!],
  );
}

/// A subscription's countries switched off, or the general lists where it has none of its own yet.
extension SubCountries on SubInfo? {
  /// the lists as in force: Russia is never off while the routes of another country need it
  List<String> offOr(RuleSettings r) => r.withRussia(offKept(r));
  List<String> offLteOr(RuleSettings r) => r.withRussia(offLteKept(r));
  List<String> offSpareOr(RuleSettings r) => r.withRussia(offSpareKept(r));

  /// the lists as the user left them (what they are again back in Russia)
  List<String> offKept(RuleSettings r) => this?.off ?? r.hidden;
  List<String> offLteKept(RuleSettings r) => this?.offLte ?? r.hiddenLte;
  List<String> offSpareKept(RuleSettings r) => this?.offSpare ?? r.hiddenSpare;
}

const _keep = Object();

/// Everything the screens show.
class EngineState {
  /// What the settings' pages show: the state less what moves every few seconds (the traffic, the pings, the open
  /// connections, the services' delays). The servers' delays come as a list made anew at every poll, so they are told by
  /// their values. A page that watches this is built again when something it shows changes, not at every poll: built
  /// every two or three seconds, the heavier pages made the scroll stutter.
  Object get settled => (
    ready,
    phase,
    error,
    network,
    url,
    servers,
    rules,
    selected,
    autoNow,
    subs,
    providers,
    trimmed,
    updating,
    subFlash,
    subErrors,
    exitIp,
    homeCountry,
    offline,
    networkTags,
    homeServers,
    Object.hashAll([for (final e in states) Object.hash(e.tag, e.delay)]),
  );

  const EngineState({
    this.ready = false,
    this.phase = Phase.off,
    this.error,
    this.network = 'wifi',
    this.url = '',
    this.servers = const [],
    this.rules = const RuleSettings(),
    this.states = const [],
    this.selected,
    this.autoNow,
    this.pings = const [],
    this.probeSeq = 0,
    this.heldPing,
    this.up = 0,
    this.down = 0,
    this.open = 0,
    this.vpnConnections = 0,
    this.directConnections = 0,
    this.totalUp = 0,
    this.totalDown = 0,
    this.since,
    this.note,
    this.rev = 0,
    this.subTitle,
    this.subExpire,
    this.sites = const {},
    this.exitIp = '',
    this.subs = const [],
    this.providers = const {},
    this.trimmed = const {},
    this.vpnBytes = 0,
    this.directBytes = 0,
    this.sitesMeasured = false,
    this.networkTags = const {},
    this.homeServers = 0,
    this.homeCountry = '',
    this.siteServers = const {},
    this.updating = const {},
    this.subFlash = const {},
    this.subErrors = const {},
    this.offline = false,
  });

  final bool ready;
  final Phase phase;
  final String? error;

  /// 'wifi' or 'mobile': the network the phone is on
  final String network;
  final String url;

  /// the subscription's servers (sing-box outbounds)
  final List<Map<String, Object?>> servers;
  final RuleSettings rules;

  /// the servers with their last delay, as the core reports them
  final List<ServerState> states;
  final String? selected;
  final String? autoNow;

  /// the last answers of the probe through the server in use (null: lost), the newest last
  final List<int?> pings;

  /// monotonic counter incremented on every completed probe (keeps UI animations in 1:1 sync even after [pings] caps at [keptPings])
  final int probeSeq;

  /// the figure on the screen, held while the answers stay near it (see [steady])
  final int? heldPing;
  final int up;
  final int down;
  final int open;
  final int vpnConnections;
  final int directConnections;
  final int totalUp;
  final int totalDown;
  final DateTime? since;

  /// a line about what the app is doing (loading the subscription...)
  final String? note;

  /// counts every new reading of the histories and the flows: the pages that draw them follow it
  final int rev;

  /// the provider's name for the subscription and when it ends
  final String? subTitle;
  final DateTime? subExpire;

  /// the delay to each service on the home screen, by key (null: no answer)
  final Map<String, int?> sites;
  final bool sitesMeasured;

  /// the servers each network's Auto was given at the last start ('wifi', 'mobile'): what the core chooses from there
  /// (the countries switched off and the spare servers not let in are not among them)
  final Map<String, Set<String>> networkTags;

  /// how many WireGuard servers of the user's own are saved (the Server mode needs one)
  final int homeServers;

  /// the country the phone is in (two letters), where what goes direct leaves from; '' when it cannot be told
  final String homeCountry;

  /// the server each service's own group is on (multi-server mode), by the service's key
  final Map<String, String> siteServers;

  /// the subscriptions being loaded now (by link), and the outcome of the last load for a couple of seconds
  final Set<String> updating;
  final Map<String, bool> subFlash;

  /// subscriptions whose most recent refresh failed or returned decoy/limit messages (cleared on success)
  final Set<String> subErrors;

  /// the phone has no network at all (no Wi-Fi, no mobile data): the ping says so instead of a dash
  final bool offline;

  /// the address and country the traffic leaves from (when the IP check is on)
  final String exitIp;

  /// the subscriptions kept, and the name of the one each server came from
  final List<SubInfo> subs;
  final Map<String, String> providers;

  /// the subscriptions cut to the limit: their name and how many servers they have in all
  final Map<String, int> trimmed;

  /// what this session moved through a server and direct
  final int vpnBytes;
  final int directBytes;

  bool get on => phase == Phase.on;

  /// the server the traffic goes through now: the one chosen, or what Auto has chosen
  String? get current {
    final s = selected;
    if (s == null) return null;
    return s.startsWith('auto') ? autoNow : s;
  }

  int? get ping =>
      pings.isEmpty || pings.last == null ? null : steady(heldPing, pings.last);

  /// A delay as it is shown: the figure that was there stays until the new one is 20 ms or more away from it (a figure
  /// that moved by a few milliseconds at every poll only drew the eye). No answer is shown as it is.
  static int? steady(int? shown, int? now) =>
      shown != null && now != null && (now - shown).abs() < 20 ? shown : now;

  /// the share of the probes lost in the history kept, in percent
  double get loss => pings.length < 8
      ? 0
      : pings.where((p) => p == null).length * 100 / pings.length;

  /// the servers of the network the phone is on (all of them when it has none of its own); on mobile data the
  /// whitelist ones and, after them, the ordinary ones as the spare ones
  List<ServerState> get shown {
    final mobile = network == 'mobile';
    // on mobile data the whitelist servers only, when there are some: the ordinary ones are only its spares (Auto still
    // has them), not what the screen lists (they showed in the list and the deck among the whitelist ones)
    List<ServerState> mobileOnly(List<ServerState> list) {
      if (!mobile) return list;
      final whitelist = list
          .where((s) => Networks.isMobileOnly(s.tag))
          .toList();
      return whitelist.isEmpty ? list : whitelist;
    }

    // the servers the network's Auto was given, when known: only those are the network's own
    final given = networkTags[mobile ? 'mobile' : 'wifi'];
    if (given != null && given.isNotEmpty) {
      final ownGiven = states.where((s) => given.contains(s.tag)).toList();
      if (ownGiven.isNotEmpty) return mobileOnly(ownGiven);
    }
    final own = states
        .where((s) => Networks.isMobileOnly(s.tag) == mobile)
        .toList();
    if (own.isEmpty) return states;
    return own;
  }

  /// the ping that counts as slow (red) on the network the phone is on
  int get slowAt => network == 'mobile' ? rules.slowMsLte : rules.slowMs;

  /// the servers of the network the phone is on that answered their last test, the fastest first
  List<ServerState> get answering =>
      shown
          .where((s) => s.delay != null && s.delay! < 65000 && _awake(s))
          .toList()
        ..sort((a, b) => a.delay!.compareTo(b.delay!));

  /// the servers Auto lets sleep now: their last answer is older than two of its rounds (they are only tested in the
  /// full rounds, a few at a time); they still count for the choice, but are not "active"
  List<ServerState> get sleeping => shown
      .where((s) => s.delay != null && s.delay! < 65000 && !_awake(s))
      .toList();

  bool _awake(ServerState s) {
    final at = s.at;
    if (at == null) return true;
    final round = rules.rarePolls ? 4 : 2;
    return DateTime.now().difference(at) < Duration(seconds: round * 120 + 30);
  }

  EngineState copyWith({
    bool? ready,
    Phase? phase,
    Object? error = _keep,
    String? network,
    String? url,
    List<Map<String, Object?>>? servers,
    RuleSettings? rules,
    List<ServerState>? states,
    Object? selected = _keep,
    Object? autoNow = _keep,
    List<int?>? pings,
    int? probeSeq,
    int? heldPing,
    int? up,
    int? down,
    int? open,
    int? vpnConnections,
    int? directConnections,
    int? totalUp,
    int? totalDown,
    Object? since = _keep,
    Object? note = _keep,
    int? rev,
    Object? subTitle = _keep,
    Object? subExpire = _keep,
    Map<String, int?>? sites,
    bool? sitesMeasured,
    Map<String, Set<String>>? networkTags,
    int? homeServers,
    String? homeCountry,
    Map<String, String>? siteServers,
    Set<String>? updating,
    Map<String, bool>? subFlash,
    Set<String>? subErrors,
    bool? offline,
    String? exitIp,
    List<SubInfo>? subs,
    Map<String, String>? providers,
    Map<String, int>? trimmed,
    int? vpnBytes,
    int? directBytes,
  }) => EngineState(
    ready: ready ?? this.ready,
    phase: phase ?? this.phase,
    error: identical(error, _keep) ? this.error : error as String?,
    network: network ?? this.network,
    url: url ?? this.url,
    servers: servers ?? this.servers,
    rules: rules ?? this.rules,
    states: states ?? this.states,
    selected: identical(selected, _keep) ? this.selected : selected as String?,
    autoNow: identical(autoNow, _keep) ? this.autoNow : autoNow as String?,
    pings: pings ?? this.pings,
    probeSeq: probeSeq ?? this.probeSeq,
    heldPing: heldPing ?? this.heldPing,
    up: up ?? this.up,
    down: down ?? this.down,
    open: open ?? this.open,
    vpnConnections: vpnConnections ?? this.vpnConnections,
    directConnections: directConnections ?? this.directConnections,
    totalUp: totalUp ?? this.totalUp,
    totalDown: totalDown ?? this.totalDown,
    since: identical(since, _keep) ? this.since : since as DateTime?,
    note: identical(note, _keep) ? this.note : note as String?,
    rev: rev ?? this.rev,
    subTitle: identical(subTitle, _keep) ? this.subTitle : subTitle as String?,
    sites: sites ?? this.sites,
    sitesMeasured: sitesMeasured ?? this.sitesMeasured,
    networkTags: networkTags ?? this.networkTags,
    homeServers: homeServers ?? this.homeServers,
    homeCountry: homeCountry ?? this.homeCountry,
    siteServers: siteServers ?? this.siteServers,
    updating: updating ?? this.updating,
    subFlash: subFlash ?? this.subFlash,
    subErrors: subErrors ?? this.subErrors,
    offline: offline ?? this.offline,
    exitIp: exitIp ?? this.exitIp,
    subs: subs ?? this.subs,
    providers: providers ?? this.providers,
    trimmed: trimmed ?? this.trimmed,
    vpnBytes: vpnBytes ?? this.vpnBytes,
    directBytes: directBytes ?? this.directBytes,
    subExpire: identical(subExpire, _keep)
        ? this.subExpire
        : subExpire as DateTime?,
  );
}

final engineProvider = NotifierProvider<Engine, EngineState>(Engine.new);

/// The app's one engine: the subscription, the rules, the connection and what the core reports while it runs.
class Engine extends Notifier<EngineState> {
  /// Internal getter so `part`-file extensions (`engine_speed.dart`, `engine_backup.dart`) read state cleanly.
  EngineState get _state => state;
  /// Set by an app built on this logic that has less in it (AVET Mini): whatever is read from disk or chosen goes through
  /// it, so what that app does not have stays off. Null in AVET.
  static RuleSettings Function(RuleSettings)? hold;

  /// when the state last changed (Atlas's watch tells by it whether the page should have been built again)
  static DateTime changedAt = DateTime.now();

  @override
  set state(EngineState value) {
    changedAt = DateTime.now();
    super.state = value;
  }

  String? _dir;

  /// the app's folder (the journal and the saved data are in it)
  String? get dir => _dir;

  /// A copy of the config the core runs, without keys and passwords, beside the diagnostic log: to read the real rules
  /// after a run (which ones are there, which do nothing). Overwritten at every start; never throws.
  void _dumpForAudit(Map<String, Object?> config) {
    try {
      const secret = {
        'uuid',
        'password',
        'public_key',
        'short_id',
        'private_key',
        'pre_shared_key',
        'secret',
        'username',
        'auth_str',
        'obfs',
      };
      Object? clean(Object? v) => switch (v) {
        Map() => {
          for (final e in v.entries)
            '${e.key}': secret.contains(e.key) ? '…' : clean(e.value),
        },
        List() => [for (final x in v) clean(x)],
        _ => v,
      };
      File(
        '/storage/emulated/0/Android/data/app.avet/files/config_audit.json',
      ).writeAsStringSync(jsonEncode(clean(config)));
    } catch (_) {}
  }

  String? _frontCached;
  bool _frontRead = false;

  /// The server the deck of Atlas had in front last time: on a cold start the card is drawn with it at once (the
  /// servers' states come a few seconds later, and until then the deck was empty: only the map was seen, and the rest
  /// came in with a jerk).
  String? get rememberedFront {
    if (!_frontRead && _dir != null) {
      _frontRead = true;
      try {
        final f = File('$_dir/last_front');
        if (f.existsSync()) _frontCached = f.readAsStringSync();
      } catch (_) {}
    }
    final t = _frontCached;
    return t != null && state.servers.any((x) => x['tag'] == t) ? t : null;
  }

  void rememberFront(String tag) {
    if (_dir == null || tag == _frontCached) return;
    _frontCached = tag;
    _frontRead = true;
    try {
      File('$_dir/last_front').writeAsStringSync(tag);
    } catch (_) {}
  }

  Control? _control;
  Timer? _poll;
  Timer? _probe;
  Timer? _conn;
  Timer? _sites;

  /// Whether the home screen is in front: the delays to its services are measured only then (each round opens a dozen
  /// connections with their handshakes: a burst of work that nobody sees on another page).
  static final homeShown = ValueNotifier<bool>(true);
  DateTime _sitesAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// The services' delays are looked at again and again only while a mode of several servers is on (they follow the
  /// groups' choice). Otherwise once, when the app is opened; and again while nothing has answered yet.
  bool get _sitesFollow {
    final r = state.rules;
    final hasMulti =
        r.aiGroup ||
        (state.network == 'mobile' ? r.siteGroupsLte : r.siteGroups);
    if ((r.style == 4 || r.style == 2) && !hasMulti) return false;
    return hasMulti ||
        !state.sitesMeasured ||
        state.sites.values.every((v) => v == null);
  }

  void _seenHome() {
    if (homeShown.value &&
        state.on &&
        _sitesFollow &&
        DateTime.now().difference(_sitesAt) > const Duration(seconds: 20)) {
      unawaited(measureSites());
    }
  }

  Timer? _autoTimer;
  Timer? _homeTimer;
  Timer? _ipTimer;
  Timer? _wakeCarryTimer;
  bool _measuring = false;
  StreamSubscription<({int up, int down})>? _traffic;
  final _slowAuto = SlowAuto();
  bool _probing = false;

  /// the traffic and the ping over time, kept on disk (what the Statistics show)
  HistoryStore? history;

  /// what the session's connections moved, by line (what the Topology shows)
  final flows = FlowTracker();

  /// an answer has come on this connection: the probes lost before it (the tunnel coming up) are not recorded
  bool _answered = false;

  /// the answers kept: the history the graph shows
  // (as many as the pixels of Atlas's ping chart: kept 24, its upper row never filled past four)
  static const keptPings = 40;

  File get _urlFile => File('$_dir/subscription_url.txt');
  File get _bodyFile => File('$_dir/subscription.txt');
  File get _infoFile => File('$_dir/subscription_info.json');
  File get _subsFile => File('$_dir/subscriptions.json');
  File get _rulesFile => File('$_dir/rules.json');
  // the user's own WireGuard servers (with their private keys: only in the app's own folder)
  File get _wgFile => File('$_dir/wireguard.json');

  bool _disposed = false;

  @override
  EngineState build() {
    _disposed = false;
    ref.onDispose(() => _disposed = true);
    ref.onDispose(_stopLive);
    ref.onDispose(() {
      _autoTimer?.cancel();
      _homeTimer?.cancel();
      _restartTimer?.cancel();
      _pinnedRestartTimer?.cancel();
    });
    unawaited(_load());
    return const EngineState();
  }

  Future<void> _load() async {
    _dir = await _vpn.invokeMethod<String>('dir');
    if (_dir != null && _dir!.isNotEmpty) AppNames.initCache(_dir!);
    unawaited(
      AppNames.loadInstalledLabels().then((_) {
        if (!_disposed) state = state.copyWith(rev: state.rev + 1);
      }),
    );
    var rules = const RuleSettings();
    final subs = <SubInfo>[];
    try {
      if (_subsFile.existsSync()) {
        for (final j in jsonDecode(_subsFile.readAsStringSync()) as List) {
          subs.add(SubInfo.fromJson(j as Map));
        }
      } else if (_urlFile.existsSync() && _bodyFile.existsSync()) {
        // the single subscription of the first versions
        final info = SubInfo(
          _urlFile.readAsStringSync(),
          body: _bodyFile.readAsStringSync(),
        );
        try {
          if (_infoFile.existsSync()) {
            final i = jsonDecode(_infoFile.readAsStringSync()) as Map;
            info.title = i['title'] as String?;
            final e = i['expire'] as int?;
            if (e != null) info.expire = DateTime.fromMillisecondsSinceEpoch(e);
          }
        } catch (_) {}
        subs.add(info);
      }
    } catch (_) {}
    if (_rulesFile.existsSync()) {
      try {
        rules = RuleSettings.fromJson(
          jsonDecode(_rulesFile.readAsStringSync()) as Map,
        );
      } catch (_) {}
    }
    final held = hold;
    if (held != null) {
      rules = held(rules);
      // (written at once: the service reads this file, and without it would start what the app does not have)
      try {
        _rulesFile.writeAsStringSync(jsonEncode(rules.toJson()));
      } catch (_) {}
    }
    // the screen is in front: the service's collector (if it was running while the app was closed) saves and stops
    try {
      await _vpn.invokeMethod<void>('uiForeground', {'on': true});
    } catch (_) {}
    history = HistoryStore(File('$_dir/history.json'))..load();
    state = state.copyWith(homeServers: _wireguard().length);
    final st = await _vpn.invokeMapMethod<String, Object?>('status');
    final running = st?['running'] == true;
    state = state.copyWith(ready: true, rules: rules, subs: subs);
    unawaited(syncIcon());
    if (defaultTargetPlatform == TargetPlatform.windows) {
      unawaited(_autostartAsIs());
    }
    unawaited(_loadHomeCountry().then((_) => _locate()));
    _apply(subs);
    state = state.copyWith(phase: running ? Phase.on : Phase.off);
    if (running) {
      _speedSoon();
      // the service is already up (started at the phone's boot, or again by the system): taken over with the key of
      // its core, so the screen reads the core as after a start made here
      final secret = _runningSecret();
      if (secret != null) _takeUp(secret, st?['startedAt'] as int?);
    }
    _homeTimer = Timer.periodic(
      const Duration(seconds: 8),
      (_) => unawaited(_homeTick()),
    );
    _autoTimer = Timer.periodic(
      const Duration(minutes: 30),
      (_) => unawaited(_autoUpdate()),
    );
    unawaited(_autoUpdate());
    if (rules.autoStart && !running && state.servers.isNotEmpty) {
      unawaited(start());
    } else {
      unawaited(checkConnect());
    }
  }

  /// The running service taken over with the key of its core.
  void _takeUp(String secret, int? startedAt) {
    _control = Control(secret);
    _sessionSecret = secret;
    _answered = false;
    flows.reset();
    _readTemp();
    diag('takeover: the service was running');
    // the session goes on where the closed app left it: the time since the start, the ping history, the flows
    final saved = _readSession(secret);
    state = state.copyWith(
      since: startedAt != null && startedAt > 0
          ? DateTime.fromMillisecondsSinceEpoch(startedAt)
          : saved?.since ?? DateTime.now(),
      pings: saved?.pings ?? const [],
    );
    _resolveApps();
    _startLive();
  }

  DateTime _stoppedAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// The VPN switched on from outside (the tile in the shade) while the app lived on thinking it off: the screen said
  /// "off", and its button started the running VPN anew. Not just after the app's own stop: the service takes a moment
  /// to end.
  Future<void> _checkRunning() async {
    bool mayBe() =>
        state.ready &&
        state.phase == Phase.off &&
        DateTime.now().difference(_stoppedAt) > const Duration(seconds: 3);
    if (!mayBe()) return;
    try {
      final st = await _vpn.invokeMapMethod<String, Object?>('status');
      if (st?['pausedHome'] == true) {
        _pausedHome = true;
        state = state.copyWith(note: 'Домашний Wi-Fi · на паузе');
        return;
      }
      if (st?['running'] != true || !mayBe()) return;
      _pausedHome = false;
      final secret = _runningSecret();
      if (secret == null) return;
      state = state.copyWith(phase: Phase.on);
      _takeUp(secret, st?['startedAt'] as int?);
      _speedSoon();
    } catch (_) {}
  }

  /// Asks the system for the names and icons of the apps in the flows (those taken from the disk too: a restarted app has
  /// lost what it knew, and the flows kept by the collector name the apps by uid only).
  void _resolveApps() {
    final unknown = <String>{
      for (final k in flows.flows.keys)
        if (AppNames.needs(k.app)) k.app,
    };
    if (unknown.isEmpty) return;
    unawaited(
      AppNames.resolve(unknown).then((came) {
        if (came) state = state.copyWith(rev: state.rev + 1);
      }),
    );
  }

  /// The key of the running core's control, from the last start (null: none known).
  String? _runningSecret() {
    for (final name in const ['resume.json', 'last_start.json']) {
      try {
        final f = File('$_dir/$name');
        if (!f.existsSync()) continue;
        final s = (jsonDecode(f.readAsStringSync()) as Map)['secret'];
        if (s is String && s.isNotEmpty) return s;
      } catch (_) {}
    }
    return null;
  }

  bool _pausedHome = false;

  /// The router's address of the Wi-Fi now ('' on mobile data or none).
  Future<String> gateway() async {
    try {
      return await _vpn.invokeMethod<String>('gateway') ?? '';
    } catch (_) {
      return '';
    }
  }

  /// Remembers the router of the Wi-Fi the phone is on as a home.
  Future<bool> addHome() async {
    final g = await gateway();
    if (g.isEmpty || state.rules.homes.contains(g)) return false;
    setRules(state.rules.copyWith(homes: [...state.rules.homes, g]));
    return true;
  }

  /// Every few seconds: at a home network the VPN rests, away from it it comes back.
  Future<void> _homeTick() async {
    // (the shade pulled over the app does not take it out of sight: looked at here too)
    if (_foreground) await _checkRunning();
    // the session is kept on disk now and then (a closed app takes it up again)
    if (state.on &&
        DateTime.now().difference(_sessionSaved) >
            const Duration(seconds: 15)) {
      _saveSession();
    }
    // On Android, AvetService handles Home Wi-Fi pause/resume natively even in the background.
    // Calling Dart stop() here would send ACTION_STOP and kill the background watcher.
    if (!onComputer) {
      try {
        final st = await _vpn.invokeMapMethod<String, Object?>('status');
        final paused = st?['pausedHome'] == true;
        if (paused && state.on) {
          _pausedHome = true;
          _stopLive();
          history?.save(force: true);
          state = state.copyWith(
            phase: Phase.off,
            states: const [],
            pings: const [],
            up: 0,
            down: 0,
            open: 0,
            since: null,
            note: 'Домашний Wi-Fi · на паузе',
          );
        } else if (!paused && _pausedHome && st?['running'] == true) {
          _pausedHome = false;
          await _checkRunning();
        }
      } catch (_) {}
      return;
    }
    final r = state.rules;
    if (!r.homePause || r.homes.isEmpty || !state.ready) return;
    final g = await gateway();
    final home = g.isNotEmpty && r.homes.contains(g);
    if (home && state.on) {
      _pausedHome = true;
      await stop();
    } else if (!home && _pausedHome && state.phase == Phase.off) {
      _pausedHome = false;
      await start();
    }
  }

  /// Asks a service where the traffic leaves from (it goes through the VPN like everything else).
  /// countries' names in English by their two letters, as the system gave them
  static final englishCountries = <String, String>{};

  bool _ipBusy = false;
  int _ipRetries = 0;

  /// The country of the server in use, as two letters ("SE"), from its flag; null when it is not known.
  String? _serverCountry() {
    final tag = state.current;
    if (tag == null) return null;
    final flag = ServerName.of(tag).flag;
    if (flag == null) return null;
    final r = flag.runes.toList();
    if (r.length != 2) return null;
    return String.fromCharCodes([r[0] - 0x1F1E6 + 65, r[1] - 0x1F1E6 + 65]);
  }

  DateTime _ipTried = DateTime.fromMillisecondsSinceEpoch(0);

  /// The exit's address and country, asked of a few services in turn (one that does not answer is not the end of it);
  /// when none answers, the line stays empty and the poll asks again a little later.
  Future<void> checkIp() async {
    if (!state.on ||
        !state.rules.ipCheck ||
        state.rules.superLight ||
        _ipBusy) {
      return;
    }
    _ipBusy = true;
    _ipTried = DateTime.now();
    try {
      for (final url in const [
        'https://api.country.is/',
        'https://ipinfo.io/json',
        'https://ipwho.is/',
      ]) {
        final client = HttpClient()
          ..connectionTimeout = const Duration(seconds: 5);
        try {
          final req = await client
              .getUrl(Uri.parse(url))
              .timeout(const Duration(seconds: 6));
          final res = await req.close().timeout(const Duration(seconds: 6));
          final body = await res.transform(utf8.decoder).join();
          final j = jsonDecode(body) as Map;
          final country = '${j['country'] ?? j['country_code'] ?? ''}';
          final ip = '${j['ip'] ?? ''}';
          if (country.isEmpty || ip.isEmpty) continue;
          // the answer must come from the server's own country: one asked while the tunnel was not carrying the app's
          // traffic yet (the first seconds of a start or of a move to another network) came from the phone's own
          // address (Russia) and stayed on the screen for good. Such an answer is not shown and the address is asked
          // again a little later (a few times; then what came is shown after all)
          final expected = _serverCountry();
          if (expected != null &&
              country.toUpperCase() != expected &&
              _ipRetries < 6) {
            _ipRetries++;
            _ipTimer?.cancel();
            _ipTimer = Timer(
              const Duration(seconds: 8),
              () => unawaited(checkIp()),
            );
            return;
          }
          _ipRetries = 0;
          // the country's name in English, for the line on the home screen (asked of the system once per country)
          final code = country.toUpperCase();
          if (!englishCountries.containsKey(code)) {
            try {
              final n = await _vpn.invokeMethod<String>('countryName', {
                'code': code,
              });
              if (n != null && n.isNotEmpty && n != code) {
                englishCountries[code] = n;
              }
            } catch (_) {}
          }
          if (state.on) state = state.copyWith(exitIp: '$country · $ip');
          return;
        } catch (_) {
          // the next service
        } finally {
          client.close(force: true);
        }
      }
    } finally {
      _ipBusy = false;
    }
  }

  /// the server whose exit was asked last: not asked again while it is in use
  String? _ruSeen;
  bool _ruBusy = false;
  DateTime _ruAt = DateTime.fromMillisecondsSinceEpoch(0);

  File? get _notRuFile => _dir == null ? null : File('$_dir/ru_aside.json');

  /// The verdicts of the first check, which asked a foreign service and so put aside the servers made for those
  /// abroad: forgotten, with what the core was told of them.
  void _forgetOldVerdicts() {
    try {
      final old = File('$_dir/not_ru.json');
      if (!old.existsSync()) return;
      final tags = (jsonDecode(old.readAsStringSync()) as Map).keys.toSet();
      final broken = File('$_dir/broken.json');
      if (broken.existsSync()) {
        final m = (jsonDecode(broken.readAsStringSync()) as Map)
          ..removeWhere((k, _) => tags.contains(k));
        broken.writeAsStringSync(jsonEncode(m));
      }
      old.deleteSync();
    } catch (_) {}
  }

  /// The servers that say "Russia" and are put aside for now: found to leave elsewhere, or silent.
  Set<String> _notRu() {
    try {
      final f = _notRuFile;
      if (f == null || !f.existsSync()) return {};
      final now = DateTime.now().millisecondsSinceEpoch;
      return {
        for (final e in (jsonDecode(f.readAsStringSync()) as Map).entries)
          if (e.value is int && (e.value as int) > now) '${e.key}',
      };
    } catch (_) {
      return {};
    }
  }

  void _noteNotRu(String tag, Duration time) {
    try {
      final f = _notRuFile;
      if (f == null) return;
      final m = f.existsSync()
          ? (jsonDecode(f.readAsStringSync()) as Map).cast<String, Object?>()
          : <String, Object?>{};
      m[tag] = DateTime.now().add(time).millisecondsSinceEpoch;
      f.writeAsStringSync(jsonEncode(m));
    } catch (_) {}
  }

  /// asked for the address Russian sites see: a Russian service, so a server made for those abroad (Russian sites
  /// leave from Russia, the rest through another country) is judged by what matters
  static const ruAddressHost = 'ipv4-internet.yandex.net';

  /// The country Russian sites see the traffic through the VPN come from; null when it cannot be told.
  Future<String?> _exitCountry() async {
    Future<Object?> ask(String url) async {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 5);
      try {
        final req = await client
            .getUrl(Uri.parse(url))
            .timeout(const Duration(seconds: 6));
        final res = await req.close().timeout(const Duration(seconds: 6));
        return jsonDecode(await res.transform(utf8.decoder).join());
      } catch (_) {
        return null;
      } finally {
        client.close(force: true);
      }
    }

    final address = await ask('https://$ruAddressHost/api/v0/ip');
    if (address is! String || InternetAddress.tryParse(address) == null) {
      return null;
    }
    final where = await ask('https://api.country.is/$address');
    final c = where is Map ? '${where['country'] ?? ''}'.toUpperCase() : '';
    return c.length == 2 ? c : null;
  }

  /// Outside Russia a server is of use only when it really leaves from Russia (the banks look at the address, not at
  /// the flag in its name): the one in use is asked, twice before it is put aside.
  Future<void> _checkRuExit() async {
    final tag = state.current;
    if (!state.on ||
        !state.rules.away ||
        state.rules.homeServer ||
        // (with nothing in Russia the question would go direct and speak of the phone's own address)
        noRussia.value ||
        tag == null ||
        tag == _ruSeen ||
        _ruBusy ||
        _countryOf(tag) != 'RU') {
      return;
    }
    final now = DateTime.now();
    if (now.difference(_ruAt) < const Duration(seconds: 15)) return;
    _ruAt = now;
    _ruBusy = true;
    try {
      var got = await _exitCountry();
      if (got != null && got != 'RU') {
        await Future<void>.delayed(const Duration(seconds: 8));
        got = await _exitCountry();
      }
      if (got == null || state.current != tag || !state.on) return;
      _ruSeen = tag;
      if (got == 'RU') return;
      diag('abroad: $tag leaves from $got, not from Russia');
      _noteNotRu(tag, const Duration(days: 3));
      markBroken(_dir, tag, time: const Duration(hours: 12));
      if (Abroad.russian(state.servers, _countryOf, notRu: _notRu()).isEmpty) {
        // (the tunnel anew: the Russian things direct, and it says so)
        await restart();
      } else if (_autoLike) {
        toast('Сервер выходит не в России: беру другой');
        await _leaveSilent(tag);
      } else {
        toast('Этот сервер выходит не в России: банки могут не принять');
      }
    } finally {
      _ruBusy = false;
    }
  }

  /// the routes of another country are in force with no server in Russia to take: its things go direct
  static final noRussia = ValueNotifier<bool>(false);

  /// whether the phone's own way to the internet works (asked of a service that always goes direct)
  Future<bool> _directAnswers() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    try {
      final req = await client
          .getUrl(Uri.parse('https://${placeServices.last}/v1/ip/country.json'))
          .timeout(const Duration(seconds: 6));
      final res = await req.close().timeout(const Duration(seconds: 6));
      await res.drain<void>();
      return true;
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  /// Abroad, no server in Russia answers while the phone's own internet works: they are put aside for half an hour and
  /// the tunnel starts anew, the Russian things direct.
  Future<void> _giveUpRussia() async {
    if (!state.on ||
        !state.rules.away ||
        state.rules.homeServer ||
        noRussia.value ||
        !await _directAnswers()) {
      return;
    }
    diag('abroad: no server in Russia answers, its things go direct');
    for (final x in Abroad.russian(
      state.servers,
      _countryOf,
      notRu: _notRu(),
    )) {
      _noteNotRu('${x['tag']}', const Duration(minutes: 30));
    }
    await restart();
  }

  /// the country of the mobile network the phone is on now ('' when it cannot be told: no SIM, a tablet)
  static final netCountry = ValueNotifier<String>('');

  String get land => state.rules.land;

  /// The user says they are in [code]; the routes follow (the tunnel starts anew when they change).
  Future<bool> setLand(String code) => _setRoutes(
    state.rules.copyWith(
      land: code == 'RU' ? '' : code,
      landOn: true,
      landAsked: netCountry.value,
    ),
  );

  /// The routes made for the chosen country, on or off.
  Future<bool> setLandOn(bool on) =>
      _setRoutes(state.rules.copyWith(landOn: on, landAsked: netCountry.value));

  Future<bool> _setRoutes(RuleSettings next) async {
    final changed = next.landKey != state.rules.landKey;
    setRules(next);
    if (changed) {
      diag(
        next.landKey.isEmpty
            ? 'abroad: off'
            : 'abroad: routes for ${next.land}',
      );
      if (state.on) await restart();
    }
    return true;
  }

  /// "Not now" to the home screen's offer: not asked again while the network is of the same country.
  void declineLand() =>
      setRules(state.rules.copyWith(landAsked: netCountry.value));

  DateTime _openTestAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _networkChangedAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// The app came to the front: the servers are measured if the setting says so.
  Future<void> opened() async {
    // opening the app: the servers are measured again when the setting says so, and always when some sleep (all of them
    // are tested for a while, then the sleeping begins again)
    final r = state.rules;
    final lte = state.network == 'mobile';
    final sleeps =
        (lte ? r.strategyLte : r.strategy) == 3 &&
        (lte ? r.sleepLte : r.sleepWifi);
    if (!state.on || !(r.pingOnOpen || sleeps)) return;
    final now = DateTime.now();
    // Skip redundant full probe right after a network switch (the service already debounces testGroup for it).
    if (now.difference(_networkChangedAt) < const Duration(seconds: 20)) {
      return;
    }
    // (with the sleeping on, all of them at most once in a quarter of an hour: a forced test wakes every server for the
    // warm time, the app is opened dozens of times a day, and the sleeping hardly ever came)
    if (sleeps && now.difference(_openTestAt) < const Duration(minutes: 15)) {
      return;
    }
    _openTestAt = now;
    diag('servers: all tested at the opening${sleeps ? ' (sleeping on)' : ''}');
    await testAll();
  }

  /// The tile asked to connect: done once, when the app is in front.
  Future<void> checkConnect() async {
    await _checkRunning();
    if (state.phase != Phase.off || state.servers.isEmpty) return;
    try {
      if (await _vpn.invokeMethod<bool>('takeConnect') == true) {
        unawaited(start());
      }
    } catch (_) {}
  }

  /// Whether [raw] is a valid non-loopback, non-unspecified IP address suitable for upstream DNS.
  static bool isValidDnsIp(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return false;
    final ip = InternetAddress.tryParse(s);
    if (ip == null) return false;
    if (ip.isLoopback) return false;
    if (ip.type == InternetAddressType.IPv4 &&
        (ip.rawAddress[0] == 127 || s == '0.0.0.0')) {
      return false;
    }
    if (ip.type == InternetAddressType.IPv6 &&
        ip.rawAddress.every((b) => b == 0)) {
      return false;
    }
    return true;
  }

  /// Filters [raw] down to valid IPv4/IPv6 CIDR strings (`addr/prefix`).
  static List<String> validCidrs(Iterable<String> raw) {
    final out = <String>[];
    for (final entry in raw) {
      final s = entry.trim();
      final slash = s.indexOf('/');
      if (slash <= 0 || slash == s.length - 1) continue;
      final ip = InternetAddress.tryParse(s.substring(0, slash));
      final bits = int.tryParse(s.substring(slash + 1));
      if (ip == null || bits == null) continue;
      final maxBits = ip.type == InternetAddressType.IPv4 ? 32 : 128;
      if (bits < 0 || bits > maxBits) continue;
      out.add('${ip.address}/$bits');
    }
    return out;
  }

  /// Whether a parsed server outbound skips TLS certificate verification (`allowInsecure`).
  static bool isInsecureServer(Map<String, Object?> s) {
    final tls = s['tls'];
    return tls is Map && tls['insecure'] == true;
  }

  /// Opens Android's system VPN settings (for Always-on VPN / Kill Switch).
  Future<bool> openVpnSettings() async {
    try {
      final ok = await _vpn.invokeMethod<bool>('openVpnSettings');
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  Timer? _subRetryTimer;
  final Map<String, int> _subFailCount = {};
  final Map<String, int> _subNextRetryAt = {};

  /// The subscriptions loaded again when their time is up (the interval of the settings),
  /// with exponential backoff retry (15m / 30m / 60m) after transient network failures.
  Future<void> _autoUpdate() async {
    final general = state.rules.subHours;
    final now = DateTime.now().millisecondsSinceEpoch;
    var earliestRetry = 0;
    for (final x in [...state.subs]) {
      final hours = x.hours > 0 ? x.hours : general;
      if (hours <= 0 || x.url.startsWith('text:')) continue;
      final retryAt = _subNextRetryAt[x.url];
      final dueRegular = now - x.at >= hours * 3600 * 1000;
      final dueRetry = retryAt != null && now >= retryAt;
      if (dueRegular || dueRetry) {
        final beforeAt = x.at;
        // (a refresh by the timer does not restart the tunnel: that is for what the user did)
        _restartOnNewServers = false;
        try {
          await updateSubscription(x.url, notify: false);
        } finally {
          _restartOnNewServers = true;
        }
        final after = state.subs.where((s) => s.url == x.url).firstOrNull;
        if (after != null && after.at > beforeAt) {
          _subFailCount.remove(x.url);
          _subNextRetryAt.remove(x.url);
        } else {
          final fails = (_subFailCount[x.url] ?? 0) + 1;
          _subFailCount[x.url] = fails;
          final mins = fails == 1 ? 15 : (fails == 2 ? 30 : 60);
          final nextAt = DateTime.now().millisecondsSinceEpoch + mins * 60 * 1000;
          _subNextRetryAt[x.url] = nextAt;
          if (earliestRetry == 0 || nextAt < earliestRetry) earliestRetry = nextAt;
        }
      } else if (retryAt != null && (earliestRetry == 0 || retryAt < earliestRetry)) {
        earliestRetry = retryAt;
      }
    }
    _subRetryTimer?.cancel();
    if (earliestRetry > 0) {
      final delayMs = max(60_000, earliestRetry - DateTime.now().millisecondsSinceEpoch);
      _subRetryTimer = Timer(Duration(milliseconds: delayMs), () {
        unawaited(_autoUpdate());
      });
    }
  }

  /// the servers the running core was given (its config is built once, at the start): a subscription added, switched on
  /// or changed afterwards had its countries in the lists and not in the core, and they came only after a restart by hand
  Set<String>? _runningTags;
  Timer? _restartTimer;
  Timer? _pinnedRestartTimer;
  bool _restarting = false;
  bool _restartQueued = false;
  int _stopGen = 0;

  /// false while the subscriptions are refreshed by the timer: a restart of the tunnel is for what the user did
  bool _restartOnNewServers = true;

  /// The servers are not the ones the core runs with: the core is started again (a moment after, so that several changes
  /// in a row make one restart). Nothing when the VPN is off or the servers are the same.
  void _restartForNewServers(Set<String> now) {
    final running = _runningTags;
    if (!state.on || running == null || !_restartOnNewServers) return;
    if (now.length == running.length && now.containsAll(running)) return;
    _restartTimer?.cancel();
    _restartTimer = Timer(const Duration(milliseconds: 1500), () {
      if (!state.on) return;
      diag(
        'subs: the servers changed (${running.length} -> ${now.length}), the core starts again',
      );
      unawaited(restart());
    });
  }

  /// The servers of all the subscriptions together (a tag that is already taken gets a number), and which subscription each came from.
  /// [servers] cut to [limit], a few of each country in turn (so every country stays) and the headers of sections ("━ ОБХОД ━")
  /// kept with the servers under them; as they are when the list is short enough or [limit] is 0
  List<Map<String, Object?>> _limited(
    List<Map<String, Object?>> servers,
    int limit,
  ) {
    if (limit <= 0 || servers.length <= limit) return servers;
    final buckets = <String, List<int>>{};
    for (var i = 0; i < servers.length; i++) {
      final s = servers[i];
      // (a section header has no address: it is kept as it is, and not counted)
      if ('${s['server']}' == '0.0.0.0') continue;
      buckets.putIfAbsent(_countryOf('${s['tag']}') ?? '', () => []).add(i);
    }
    final keep = <int>{
      for (var i = 0; i < servers.length; i++)
        if ('${servers[i]['server']}' == '0.0.0.0') i,
    };
    var taken = 0;
    for (var round = 0; taken < limit; round++) {
      var any = false;
      for (final list in buckets.values) {
        if (round < list.length && taken < limit) {
          keep.add(list[round]);
          taken++;
          any = true;
        }
      }
      if (!any) break;
    }
    return [
      for (var i = 0; i < servers.length; i++)
        if (keep.contains(i)) servers[i],
    ];
  }

  void _apply(List<SubInfo> subs) {
    final servers = <Map<String, Object?>>[];
    final providers = <String, String>{};
    final used = <String>{};
    final trimmed = <String, int>{};
    for (final sub in subs) {
      if (!sub.enabled) continue;
      final parsed = Links.parseSubscription(sub.body);
      if (state.rules.subLimit > 0 && parsed.length > state.rules.subLimit) {
        trimmed[sub.name] = parsed.length;
      }
      for (final server in _limited(parsed, state.rules.subLimit)) {
        // a notice of the provider in the shape of a server (the device limit, "download the app") is not a server
        if (SubscriptionFetch.isDecoyServer(server)) continue;
        var tag = '${server['tag']}';
        // a country the user marked as a whitelist one in this subscription
        final code = _countryOf(tag);
        if (code != null &&
            sub.bs.contains(code) &&
            !Networks.isMobileOnly(tag)) {
          tag = '$tag${Links.whitelistMark}';
        }
        // the same name in another subscription: told by that subscription's letter ("№6 · C"), as the subscriptions
        // are shortened at the top of the home screen
        if (used.contains(tag)) {
          final short = shortSub(sub.name);
          if (short.isNotEmpty) tag = Links.withSuffix(tag, short[0]);
        }
        final base = tag;
        var n = 2;
        while (!used.add(tag)) {
          tag = '$base ($n)';
          n++;
        }
        servers.add({...server, 'tag': tag});
        providers[tag] = sub.name;
      }
    }
    _restartForNewServers({for (final s in servers) '${s['tag']}'});
    final first = subs.isEmpty ? null : subs.first;
    state = state.copyWith(
      subs: subs,
      servers: servers,
      providers: providers,
      trimmed: trimmed,
      url: first?.url ?? '',
      subTitle: first?.name,
      subExpire: first?.expire,
    );
  }

  void _saveSubs() => _subsFile.writeAsStringSync(
    jsonEncode([for (final x in state.subs) x.toJson()]),
  );

  /// Gives a subscription a name of the user's own ('' returns to the provider's).
  void renameSubscription(String url, String name) {
    final subs = [...state.subs];
    final i = subs.indexWhere((x) => x.url == url);
    if (i < 0) return;
    subs[i].custom = name.trim().isEmpty ? null : name.trim();
    _apply(subs);
    _saveSubs();
  }

  /// Marks (or unmarks) a country of a subscription as a whitelist one: its servers go to mobile data first.
  void markSubscriptionCountry(String url, String code, bool whitelist) {
    final subs = [...state.subs];
    final i = subs.indexWhere((x) => x.url == url);
    if (i < 0) return;
    subs[i].bs.remove(code);
    if (whitelist) subs[i].bs.add(code);
    _apply(subs);
    _saveSubs();
    if (state.on) unawaited(restart());
  }

  /// Moves a subscription to another address (the provider's new domain) and loads it from there. False: the address
  /// is no address, or another subscription has it already.
  Future<bool> changeSubscriptionUrl(String url, String other) async {
    other = other.trim();
    if (other == url) return true;
    if (!SubscriptionFetch.isAddress(other) ||
        state.subs.any((x) => x.url == other)) {
      return false;
    }
    final subs = [...state.subs];
    final i = subs.indexWhere((x) => x.url == url);
    if (i < 0) return false;
    subs[i] = subs[i].movedTo(other);
    _apply(subs);
    _saveSubs();
    await updateSubscription(other);
    return true;
  }

  /// Whether the ordinary servers of the subscription named [name] are spare ones on mobile data: its own switch, else
  /// on when it has no whitelist servers of its own.
  bool sparesOf(String? name) {
    final sub = state.subs.where((x) => x.name == name).firstOrNull;
    if (sub == null) return true;
    return sub.spares ?? !hasWhitelist(name);
  }

  /// Whether the subscription named [name] has whitelist servers.
  bool hasWhitelist(String? name) => state.providers.entries.any(
    (e) => e.value == name && Networks.isMobileOnly(e.key),
  );

  /// Switches a country of a subscription on or off: on Wi-Fi, among mobile data's whitelist servers, or (spare)
  /// among its spare ones.
  void setSubscriptionCountry(
    String url,
    String code,
    bool on, {
    required bool mobile,
    bool spare = false,
  }) {
    final subs = [...state.subs];
    final i = subs.indexWhere((x) => x.url == url);
    if (i < 0) return;
    final sub = subs[i];
    final r = state.rules;
    if (code == 'RU' && !on && r.needsRussia) {
      toast('Россия нужна, пока включены маршруты другой страны');
      return;
    }
    final list = [
      ...!mobile
          ? sub.offKept(r)
          : spare
          ? sub.offSpareKept(r)
          : sub.offLteKept(r),
    ]..remove(code);
    if (!on) list.add(code);
    if (!mobile) {
      sub.off = list;
    } else if (spare) {
      sub.offSpare = list;
    } else {
      sub.offLte = list;
    }
    _apply(subs);
    _saveSubs();
  }

  /// "The world without Russia and Belarus": those two off (or back on) everywhere, in every subscription.
  void setWithoutCis(bool on) {
    final r = state.rules.withoutCis(on);
    final subs = [...state.subs];
    for (final sub in subs) {
      final o = r.withoutCisOf(sub);
      sub
        ..off = o.$1
        ..offLte = o.$2
        ..offSpare = o.$3;
    }
    setRules(r);
    _apply(subs);
    _saveSubs();
  }

  /// Whether Russia and Belarus are off everywhere.
  bool get cisOff =>
      state.rules.cisOff &&
      state.subs.every(
        (x) => const ['RU', 'BY'].every(
          (c) =>
              x.offKept(state.rules).contains(c) &&
              x.offLteKept(state.rules).contains(c) &&
              x.offSpareKept(state.rules).contains(c),
        ),
      );

  /// Turns a subscription's spare servers (its ordinary ones, on mobile data) on or off.
  void setSubscriptionSpares(String url, bool on) {
    final subs = [...state.subs];
    final i = subs.indexWhere((x) => x.url == url);
    if (i < 0) return;
    subs[i].spares = on;
    _apply(subs);
    _saveSubs();
    if (state.on) unawaited(restart());
  }

  /// Switches a subscription on or off: its servers join or leave the list.
  void enableSubscription(String url, bool on) {
    final subs = [...state.subs];
    final i = subs.indexWhere((x) => x.url == url);
    if (i < 0) return;
    subs[i].enabled = on;
    _apply(subs);
    _saveSubs();
  }

  /// Puts a subscription first (its name is the one on the home screen and its servers come first).
  void pinSubscription(String url) {
    final subs = [...state.subs];
    final i = subs.indexWhere((x) => x.url == url);
    if (i < 0) return;
    if (state.rules.noMain) setRules(state.rules.copyWith(noMain: false));
    if (i == 0) return;
    subs.insert(0, subs.removeAt(i));
    _apply(subs);
    _saveSubs();
  }

  /// No subscription the main one: none preferred over the others.
  void unpinSubscriptions() => setRules(state.rules.copyWith(noMain: true));

  /// What the last download of a subscription tried and got, into the log (Logs): to see why a provider answers with
  /// decoys. No address and no keys are in it.
  void _logSubscription() {
    final dir = _dir;
    if (dir == null || SubscriptionFetch.trace.isEmpty) return;
    try {
      final now = DateTime.now();
      String two(int v) => v.toString().padLeft(2, '0');
      final off = now.timeZoneOffset;
      final zone =
          '${off.isNegative ? '-' : '+'}${two(off.inHours.abs())}${two(off.inMinutes.abs() % 60)}';
      final at =
          '$zone ${now.year}-${two(now.month)}-${two(now.day)} ${two(now.hour)}:${two(now.minute)}:${two(now.second)}';
      File('$dir/box.log').writeAsStringSync(
        [
          for (final l in SubscriptionFetch.trace)
            '$at INFO sub: $l${String.fromCharCode(10)}',
        ].join(),
        mode: FileMode.append,
      );
    } catch (_) {}
  }

  /// Keeps servers that were pasted in (links, a config, a list) as a subscription with no address.
  void _addLocal(String text, bool notify) {
    final servers = Links.parseSubscription(text);
    if (servers.isEmpty) {
      state = state.copyWith(
        note: 'В тексте нет серверов, которые приложение читает',
      );
      if (notify) toast('Не нашёл серверов в тексте');
      return;
    }
    final key =
        'text:${text.trim().hashCode.toRadixString(16)}${text.trim().length}';
    final subs = [...state.subs];
    final at = subs.indexWhere((x) => x.url == key);
    final info = SubInfo(
      key,
      title: 'Свои серверы',
      custom: at < 0 ? null : subs[at].custom,
      enabled: at < 0 ? true : subs[at].enabled,
      body: text,
      at: DateTime.now().millisecondsSinceEpoch,
    );
    if (at < 0) {
      subs.add(info);
    } else {
      subs[at] = info;
    }
    _apply(subs);
    _saveSubs();
    state = state.copyWith(note: 'Серверов: ${state.servers.length}');
    if (notify) toast('Добавлено серверов: ${servers.length}');
  }

  /// Sets how often one subscription is loaded again (0: as the general setting says).
  void setSubscriptionHours(String url, int hours) {
    final subs = [...state.subs];
    final i = subs.indexWhere((x) => x.url == url);
    if (i < 0) return;
    subs[i].hours = hours;
    _apply(subs);
    _saveSubs();
  }

  /// Moves a subscription to another place of the list (dragged).
  void moveSubscription(int from, int to) {
    final subs = [...state.subs];
    if (from < 0 || from >= subs.length) return;
    final item = subs.removeAt(from);
    subs.insert(to.clamp(0, subs.length), item);
    _apply(subs);
    _saveSubs();
  }

  /// Puts the subscriptions in an order: by name, by traffic used, by the day it ends, by the last load.
  void sortSubscriptions(String by, bool ascending) {
    final subs = [...state.subs];
    int cmp(SubInfo a, SubInfo b) => switch (by) {
      'usage' => a.used.compareTo(b.used),
      'expire' => (a.expire?.millisecondsSinceEpoch ?? 1 << 62).compareTo(
        b.expire?.millisecondsSinceEpoch ?? 1 << 62,
      ),
      'update' => a.at.compareTo(b.at),
      _ => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    };
    subs.sort((a, b) => ascending ? cmp(a, b) : cmp(b, a));
    _apply(subs);
    _saveSubs();
  }

  /// The servers of a subscription as the config of the core takes them (JSON), for sharing.
  String subscriptionJson(String url) {
    final i = state.subs.indexWhere((x) => x.url == url);
    if (i < 0) return '';
    return const JsonEncoder.withIndent(
      '  ',
    ).convert({'outbounds': Links.parseSubscription(state.subs[i].body)});
  }

  /// Takes a subscription out.
  void removeSubscription(String url) {
    final subs = [
      for (final x in state.subs)
        if (x.url != url) x,
    ];
    if (state.subErrors.contains(url)) {
      state = state.copyWith(subErrors: {...state.subErrors}..remove(url));
    }
    _apply(subs);
    _saveSubs();
  }

  /// Loads every subscription again.
  Future<void> refreshAll() async {
    for (final x in [...state.subs]) {
      await updateSubscription(x.url);
    }
  }

  static const _europe = {
    'AD',
    'AL',
    'AT',
    'BA',
    'BE',
    'BG',
    'CH',
    'CY',
    'CZ',
    'DE',
    'DK',
    'EE',
    'ES',
    'FI',
    'FR',
    'GB',
    'GR', //
    'HR',
    'HU',
    'IE',
    'IS',
    'IT',
    'LI',
    'LT',
    'LU',
    'LV',
    'MC',
    'MD',
    'ME',
    'MK',
    'MT',
    'NL',
    'NO',
    'PL', //
    'PT', 'RO', 'RS', 'SE', 'SI', 'SK', 'SM', 'UA', 'VA', 'XK',
  };

  /// A server's country code from the flag in its name (null: none).
  static String? countryOf(String tag) => _countryOf(tag);

  /// How often Auto checks the servers of a network: the optimal strategy by the ping setting, the quick one often
  /// (mobile data: every half minute), the steady one rarely.
  static String autoInterval(RuleSettings r, bool lte) {
    final base = _autoInterval(r, lte);
    var seconds =
        int.parse(base.substring(0, base.length - 1)) *
        (base.endsWith('m') ? 60 : 1);
    // Superlight, fewer polls: the checks are twice as rare
    if (r.rarePolls) seconds *= 2;
    // Fewer hops: the servers are checked at the most every half an hour
    final few = r.fewHopsOf(lte);
    if (few && seconds < 1800) seconds = 1800;
    if (!r.rarePolls && !few) return base;
    return seconds % 60 == 0 ? '${seconds ~/ 60}m' : '${seconds}s';
  }

  static String _autoInterval(RuleSettings r, bool lte) {
    return switch (lte ? r.strategyLte : r.strategy) {
      1 => lte ? '30s' : '1m',
      2 => '${r.pingEvery * 2}m',
      // the smart choice takes a window of measurements: rounds often enough to fill it in a few minutes
      3 => lte ? '60s' : '2m',
      _ => '${r.pingEvery}m',
    };
  }

  /// The options of the smart choice for a network's Auto, or null when that network does not use it.
  static Map<String, Object?>? autoSmart(
    RuleSettings r,
    bool lte, {
    String? memory,
    String? pins,
  }) {
    if ((lte ? r.strategyLte : r.strategy) != 3) return null;
    final base = lte
        ? {
            'smart': true,
            'smart_dwell': '90s',
            'smart_gain_ms': 20,
            'smart_gain_pct': 20,
            'smart_country_pct': 30,
            'smart_window': 6,
          }
        : {
            'smart': true,
            'smart_dwell': '5m',
            'smart_gain_ms': 30,
            'smart_gain_pct': 25,
            'smart_country_pct': 40,
            'smart_window': 7,
          };
    // the points (the core scores each server out of 100: speed first, then steadiness, the real connections and the habit
    // for the countries used most); the margins above are the old ones in ms, kept for a core without points
    final few = r.fewHopsOf(lte);
    base
      ..['smart_points'] = true
      ..['smart_gain_pts'] = few ? (lte ? 30 : 25) : (lte ? 4 : 6)
      ..['smart_country_pts'] = few ? 8 : 4
      ..['smart_habit'] = r.habitPoints;
    if (memory != null) base['smart_memory'] = memory;
    if (pins != null) base['smart_pins'] = pins;
    if (r.fewHopsOf(lte)) {
      // Fewer hops: a server is held for long and left only for a clearly better one
      base
        ..['smart_dwell'] = '20m'
        ..['smart_gain_ms'] = lte
            ? RuleSettings.fewHopsLteMs
            : RuleSettings.fewHopsWifiMs
        ..['smart_gain_pct'] = 40
        ..['smart_country_pct'] = 60;
    }
    if (!(lte ? r.sleepLte : r.sleepWifi)) return base;
    // the others sleep: the best ones (and a few in turn) are tested, all of them together now and then
    return {
      ...base,
      'smart_active': r.sleepCountOf(lte),
      'smart_explore': lte ? 2 : 3,
      'smart_full': lte ? '20m' : '30m',
      // after a start, and after every forced test (the app opened, the network changed, the bolt) all the servers are
      // tested for this long before the sleeping begins
      'smart_warm': '5m',
    };
  }

  /// Writes the pinned servers where the core reads them (it looks at the file in every round, so a change needs no restart);
  /// returns the path.
  String _writePins(List<String> pinned) {
    final path = '$_dir/pinned.json';
    try {
      File(path).writeAsStringSync(jsonEncode(pinned));
    } catch (_) {}
    return path;
  }

  /// Pins a server, or lets it go (a long press in the list): Auto keeps a pinned server awake and tested, so the sleeping
  /// never leaves it unmeasured, and it is there when it is the best.
  void togglePin(String tag) {
    final now = state.rules.pinned;
    final next = now.contains(tag)
        ? [
            for (final t in now)
              if (t != tag) t,
          ]
        : [...now, tag];
    setRules(state.rules.copyWith(pinned: next));
    _writePins(next);
    toast(
      now.contains(tag)
          ? 'Сервер убран из избранного'
          : 'Сервер добавлен в избранное ★',
    );
  }

  /// Stars all [tags] in a country group, or removes all of them if any are already starred.
  void togglePinGroup(Iterable<String> tags) {
    final set = tags.toSet();
    if (set.isEmpty) return;
    if (set.length == 1) {
      togglePin(set.first);
      return;
    }
    final now = state.rules.pinned;
    final anyPinned = now.any(set.contains);
    final next = anyPinned
        ? [
            for (final t in now)
              if (!set.contains(t)) t,
          ]
        : [
            ...now,
            for (final t in set)
              if (!now.contains(t)) t,
          ];
    setRules(state.rules.copyWith(pinned: next));
    _writePins(next);
    toast(
      anyPinned
          ? 'Страна убрана из избранного'
          : 'Страна добавлена в избранное ★',
    );
  }

  /// How much faster another server must be for Auto to change to it.
  static int autoTolerance(RuleSettings r, bool lte) {
    final own = lte ? r.autoTolLte : r.autoTol;
    final tolerance = switch (lte ? r.strategyLte : r.strategy) {
      1 => 10,
      2 => max(own * 4, 200),
      3 => 50, // not used by the smart choice (it has its own margins)
      _ => own,
    };
    // Fewer hops: another server has to be faster by 400 ms (600 on mobile data) before the choice leaves the one in use
    return r.fewHopsOf(lte)
        ? max(
            tolerance,
            lte ? RuleSettings.fewHopsLteMs : RuleSettings.fewHopsWifiMs,
          )
        : tolerance;
  }

  /// The page the ping is measured against: the chosen one (Google by default), over HTTP or HTTPS as the setting says.
  static String pingTarget(RuleSettings rules) => withScheme(
    rules,
    rules.pingUrl.isEmpty ? ConfigBuilder.testUrl : rules.pingUrl,
  );

  /// [url] over HTTP or HTTPS as the ping setting says.
  static String withScheme(RuleSettings rules, String url) {
    return rules.pingHttp
        ? url.replaceFirst('https://', 'http://')
        : url.replaceFirst('http://', 'https://');
  }

  static String? _countryOf(String tag) {
    final flag = ServerName.of(tag).flag;
    if (flag == null) return null;
    final runes = flag.runes.toList();
    if (runes.length < 2) return null;
    return String.fromCharCodes([
      for (final r in runes.take(2)) r - 0x1F1E6 + 0x41,
    ]);
  }

  /// AVET Mini's "all but the CIS" means every country of it, not Russia and Belarus only as AVET's switch does.
  static bool wholeCis = false;

  static const cisCountries = {
    'RU',
    'BY',
    'AM',
    'AZ',
    'KZ',
    'KG',
    'MD',
    'TJ',
    'UZ',
  };

  /// Whether the choice of a region leaves the servers of the country [code] (see [wholeCis]; routes of another
  /// country need Russia, and the choice is not applied then).
  static bool regionLeaves(String code, RuleSettings rules) {
    if (rules.europeOnly) return _europe.contains(code);
    if (wholeCis && rules.cisOnly && !rules.needsRussia) {
      return !cisCountries.contains(code);
    }
    return true;
  }

  /// The servers the region switches leave: Europe only, or the world without Russia and Belarus; the whitelist servers
  /// (for mobile data) always stay, and a switch that would leave nothing is not applied.
  static List<Map<String, Object?>> _regionFiltered(
    List<Map<String, Object?>> servers,
    RuleSettings rules, {
    bool mobile = false,
    SubInfo? Function(String tag)? subOf,
  }) {
    // (the countries' own switches decide, for each network and each subscription on its own: a country off in one
    // subscription is not off in another)
    bool stays(Map<String, Object?> s) {
      final tag = '${s['tag']}';
      final sub = subOf?.call(tag);
      final off = mobile ? sub.offLteOr(rules) : sub.offOr(rules);
      final spareOff = mobile ? sub.offSpareOr(rules) : off;
      final whitelist = Networks.isMobileOnly(tag);
      final code = _countryOf(tag);
      // the whitelist servers are for mobile data: Wi-Fi's list does not count them, LTE's list does
      if (whitelist && !mobile) return true;
      // mobile data: a country's whitelist servers and its ordinary ones (the spare ones) are switched apart
      if (code != null && (whitelist ? off : spareOff).contains(code)) {
        return false;
      }
      if (whitelist) return true;
      return code == null ? !rules.europeOnly : regionLeaves(code, rules);
    }

    final left = [
      for (final s in servers)
        if (stays(s)) s,
    ];
    return left.isEmpty ? servers : left;
  }

  void setRules(RuleSettings rules) {
    rules = hold?.call(rules) ?? rules;
    final prev = state.rules;
    final limitChanged = rules.subLimit != prev.subLimit;
    final toSuperLight = rules.superLight && !prev.superLight;
    if (defaultTargetPlatform == TargetPlatform.windows &&
        rules.pcAutostart != prev.pcAutostart) {
      unawaited(_autostart(rules.pcAutostart));
    }
    state = state.copyWith(rules: rules);
    if (toSuperLight) {
      _forgetSpeed();
      // (nor the address of the exit: its check is off there, and the one asked before stood on under other countries)
      state = state.copyWith(exitIp: '');
    }
    // (the limit of the servers of a subscription: the lists are made anew; the tunnel starts again if the servers are others)
    final widgetLookChanged = rules.accent != prev.accent ||
        rules.tintIcon != prev.tintIcon ||
        rules.style != prev.style ||
        rules.theme != prev.theme ||
        rules.paperTone != prev.paperTone ||
        rules.sandM3 != prev.sandM3;
    final activeTags = {for (final s in state.servers) '${s['tag']}'};
    final prevPinned = prev.pinned.where(activeTags.contains).toSet();
    final nextPinned = rules.pinned.where(activeTags.contains).toSet();
    final toggleOnlyPinned =
        rules.onlyPinned != prev.onlyPinned &&
        (prevPinned.isNotEmpty || nextPinned.isNotEmpty);
    final pinnedChanged =
        rules.onlyPinned && !setEquals(nextPinned, prevPinned);
    if (limitChanged) _apply(state.subs);
    _rulesFile.writeAsStringSync(jsonEncode(rules.toJson()));
    unawaited(syncIcon());
    if (widgetLookChanged && !onComputer) {
      unawaited(_vpn.invokeMethod<void>('refreshWidget').catchError((_) {}));
    }
    if (rules.automation != prev.automation && !onComputer) {
      unawaited(
        _vpn
            .invokeMethod<void>('setAutomation', {'enabled': rules.automation})
            .catchError((_) {}),
      );
    }
    final activeOrConnecting = state.on || state.phase == Phase.connecting;
    if (toggleOnlyPinned && activeOrConnecting && _dir != null) {
      _pinnedRestartTimer?.cancel();
      unawaited(restart());
    } else if (pinnedChanged && activeOrConnecting && _dir != null) {
      _pinnedRestartTimer?.cancel();
      _pinnedRestartTimer = Timer(const Duration(milliseconds: 1200), () {
        if ((state.on || state.phase == Phase.connecting) && _dir != null) {
          unawaited(restart());
        }
      });
    }
  }

  /// The switch shows what Windows has: the installer can turn the start with Windows on, and an uninstall off.
  Future<void> _autostartAsIs() async {
    bool? on;
    try {
      on = await _vpn.invokeMethod<bool>('autostartState');
    } catch (_) {}
    if (on == null || on == state.rules.pcAutostart) return;
    state = state.copyWith(rules: state.rules.copyWith(pcAutostart: on));
    _rulesFile.writeAsStringSync(jsonEncode(state.rules.toJson()));
  }

  /// Windows told to start AVET at the logon, or no longer; the switch goes back when it would not.
  Future<void> _autostart(bool on) async {
    var done = false;
    try {
      done = await _vpn.invokeMethod<bool>('autostart', {'on': on}) == true;
    } catch (_) {}
    if (!done && state.rules.pcAutostart == on) {
      state = state.copyWith(rules: state.rules.copyWith(pcAutostart: !on));
      _rulesFile.writeAsStringSync(jsonEncode(state.rules.toJson()));
      toast('Windows не дала изменить автозапуск');
    }
  }

  /// Superlight measures no speed by itself: the figures measured before it, or through another server, are not shown
  /// as if they were of now ("замерить" stands in their place until the user asks).
  void _forgetSpeed() {
    if (speed.value.running) return;
    speed.value = (
      down: null,
      up: null,
      direct: null,
      at: null,
      running: false,
    );
  }

  /// the icon the launcher shows now: -1 the usual one, else the palette place of the accent it is tinted in (-2: not told yet)
  int _iconShown = -2;

  /// Resolves which launcher icon alias should be shown (-1 = default icon, 36 = monochrome graphite-A IconA36).
  static int launcherIconFor(RuleSettings r) {
    if (!r.tintIcon) return -1;
    return r.accent >= 0
        ? r.accent
        : (r.style == 4 ? 36 : (r.style >= 1 ? 18 : 0));
  }

  /// Shows the launcher icon in the colour of the accent when the setting asks for it (the manifest has an alias of the
  /// activity for each accent; the system takes a few seconds to redraw the icon), else the usual one.
  Future<void> syncIcon() async {
    // (an app built on this logic has one icon, and no launcher entries to switch between)
    if (hold != null) return;
    final want = launcherIconFor(state.rules);
    if (want == _iconShown) return;
    _iconShown = want;
    try {
      await _vpn.invokeMethod<void>('setIcon', {'index': want});
    } catch (_) {}
  }

  /// The id of this install that providers limit devices by (made once, kept in the app's folder).
  String get deviceId {
    final f = File('$_dir/device_id.txt');
    if (!f.existsSync()) f.writeAsStringSync(SubscriptionFetch.newDeviceId());
    return f.readAsStringSync().trim();
  }

  /// Takes an id the user gives (that of a device the provider already knows): letters, digits and dashes.
  bool setDeviceId(String value) {
    final v = value.trim();
    if (!RegExp(r'^[A-Za-z0-9_-]{8,64}$').hasMatch(v)) return false;
    File('$_dir/device_id.txt').writeAsStringSync(v);
    return true;
  }

  /// Subscriptions that did not load while the VPN was off (the provider's address may be blocked on this network):
  /// loaded again through the tunnel once it is up.
  final Set<String> _retryThroughTunnel = {};

  /// Loads the subscription from [url] and keeps it.
  Future<void> updateSubscription(String url, {bool notify = true}) async {
    url = url.trim();
    if (url.isEmpty) return;
    // servers kept by themselves (pasted in, with no address): nothing to load again
    if (url.startsWith('text:')) {
      if (notify) toast('Это список серверов без ссылки: обновлять нечего');
      return;
    }
    // a link or a config pasted in instead of an address: its servers are kept as a subscription of their own
    if (!SubscriptionFetch.isAddress(url)) {
      _addLocal(url, notify);
      return;
    }
    url = SubscriptionFetch.unwrap(url);
    state = state.copyWith(
      note: 'Загружаю подписку…',
      error: null,
      updating: {...state.updating, url},
    );
    if (notify) toast('Обновляю подписку…');
    var ok = false;
    try {
      final idFile = File('$_dir/device_id.txt');
      if (!idFile.existsSync()) {
        idFile.writeAsStringSync(SubscriptionFetch.newDeviceId());
      }
      final got = await SubscriptionFetch.fetch(
        url,
        deviceId: idFile.readAsStringSync().trim(),
        prefer: state.subs.where((x) => x.url == url).firstOrNull?.agent ?? '',
      );
      _logSubscription();
      _retryThroughTunnel.remove(url);
      final subs = [...state.subs];
      final at = subs.indexWhere((x) => x.url == url);
      // what the user chose for it stays: its name, the countries switched off, the ones marked as whitelist
      final old = at < 0 ? null : subs[at];
      final decoy = SubscriptionFetch.isDecoy(got.servers);
      final hadGoodBody =
          old != null &&
          old.body.isNotEmpty &&
          !SubscriptionFetch.isDecoy(Links.parseSubscription(old.body));
      final said = SubscriptionFetch.messages(got.body).join(' · ');
      if (decoy && hadGoodBody) {
        ok = false;
        final subLabel = shortSub(old.name);
        final msg =
            '${subLabel.isEmpty ? 'Подписка' : subLabel}: провайдер не отдал серверы ($said)';
        state = state.copyWith(note: msg);
        if (notify) toast(msg);
      } else {
        final info = SubInfo(
          url,
          custom: old?.custom,
          enabled: old?.enabled ?? true,
          bs: old?.bs,
          spares: old?.spares,
          off: old?.off,
          offLte: old?.offLte,
          offSpare: old?.offSpare,
          agent: got.agent,
          used: SubscriptionFetch.lastUsed,
          total: SubscriptionFetch.lastTotal,
          title: got.title,
          expire: got.expire,
          body: got.body,
          at: DateTime.now().millisecondsSinceEpoch,
          hours: old?.hours ?? 0,
          web: SubscriptionFetch.lastWeb,
          support: SubscriptionFetch.lastSupport,
        );
        if (at < 0) {
          subs.add(info);
        } else {
          subs[at] = info;
        }
        _apply(subs);
        _saveSubs();
        ok = !decoy;
        final subLabel = shortSub(info.name);
        state = state.copyWith(
          note: decoy
              ? '${subLabel.isEmpty ? 'Провайдер' : subLabel}: $said'
              : 'Серверов: ${state.servers.length}',
        );
        if (notify) {
          toast(
            decoy
                ? '${subLabel.isEmpty ? 'Провайдер не отдал серверы' : '$subLabel: провайдер не отдал серверы'}: $said'
                : 'Подписка обновлена · серверов: ${state.servers.length}',
          );
        }
      }
    } catch (e) {
      // without the VPN the address may be blocked: the app's own requests go through the tunnel once it is up
      final later = !state.on && state.servers.isNotEmpty;
      if (later) _retryThroughTunnel.add(url);
      state = state.copyWith(
        note: later
            ? 'Не загрузилась напрямую — повторю через VPN после подключения'
            : 'Не загрузилась: $e',
      );
      if (notify) {
        toast(
          later
              ? 'Не загрузилась напрямую — повторю через VPN после подключения'
              : 'Не удалось обновить подписку',
        );
      }
    } finally {
      final nextErrors = {...state.subErrors};
      if (ok) {
        nextErrors.remove(url);
      } else {
        nextErrors.add(url);
      }
      state = state.copyWith(
        updating: {...state.updating}..remove(url),
        subFlash: {...state.subFlash, url: ok},
        subErrors: nextErrors,
      );
      // the outcome stays on the card for a moment: a tick or a cross in place of the sign
      Timer(const Duration(seconds: 2), () {
        state = state.copyWith(subFlash: {...state.subFlash}..remove(url));
      });
    }
  }

  Future<void> toggle() async {
    if (state.phase == Phase.connecting) return;
    if (state.on) return stop();
    return start();
  }

  Future<void> stop() async {
    _stopGen++;
    _pinnedRestartTimer?.cancel();
    _restartTimer?.cancel();
    _restartQueued = false;
    _stoppedAt = DateTime.now();
    _temp = null;
    _aiFailed.clear();
    _aiFailoverBusy.clear();
    _writeTemp();
    await _vpn.invokeMethod('stop');
    _stopLive();
    history?.save(force: true);
    state = state.copyWith(
      phase: Phase.off,
      states: const [],
      pings: const [],
      up: 0,
      down: 0,
      open: 0,
      vpnConnections: 0,
      directConnections: 0,
      since: null,
      selected: null,
      autoNow: null,
      sites: const {},
      sitesMeasured: false,
      exitIp: '',
      vpnBytes: 0,
      directBytes: 0,
    );
  }

  /// The saved WireGuard endpoints, as sing-box takes them.
  List<Map<String, Object?>> _wireguard() {
    try {
      if (!_wgFile.existsSync()) return const [];
      final j = jsonDecode(_wgFile.readAsStringSync()) as Map;
      return [
        for (final e in (j['endpoints'] as List? ?? const []))
          (e as Map).cast<String, Object?>(),
      ];
    } catch (_) {
      return const [];
    }
  }

  /// What the saved server is, without its keys: the peer's address and port and how many address ranges it carries.
  String? homeServerSummary() {
    final list = _wireguard();
    if (list.isEmpty) return null;
    final e = list.first;
    final peers = (e['peers'] as List? ?? const []);
    final peer = peers.isEmpty ? null : peers.first as Map;
    final ranges = (peer?['allowed_ips'] as List? ?? const []).length;
    return '${peer?['address']}:${peer?['port']} · адресов: $ranges';
  }

  /// Saves a WireGuard server from the text the user pasted (a sing-box endpoint, or a config with `endpoints`).
  /// Returns what is wrong with it, or null when it is saved.
  String? saveWireguard(String text) {
    try {
      final j = jsonDecode(text.trim());
      final raw = j is Map && j['endpoints'] is List
          ? j['endpoints'] as List
          : (j is List ? j : [j]);
      final out = <Map<String, Object?>>[];
      for (final e in raw) {
        if (e is! Map || e['type'] != 'wireguard') continue;
        final m = Map<String, Object?>.from(e.cast<String, Object?>());
        // the stock core has no `noise` (the fork's fake packets): left out, the handshake goes plain
        m.remove('noise');
        for (final k in ['address', 'private_key', 'peers']) {
          if (m[k] == null) return 'В конфиге нет поля $k';
        }
        m['tag'] = out.isEmpty ? 'home-wg' : 'home-wg-${out.length + 1}';
        out.add(m);
      }
      if (out.isEmpty) return 'Не нашёл сервер типа wireguard';
      _wgFile.writeAsStringSync(jsonEncode({'endpoints': out}));
      state = state.copyWith(homeServers: out.length);
      return null;
    } catch (_) {
      return 'Это не JSON-конфиг WireGuard';
    }
  }

  Future<void> removeWireguard() async {
    if (_wgFile.existsSync()) _wgFile.deleteSync();
    final wasOn = state.rules.homeServer;
    setRules(state.rules.copyWith(homeServer: false));
    state = state.copyWith(homeServers: 0);
    if (wasOn && state.phase != Phase.off) await restart();
  }

  /// The answers of the DNS servers from the last check (by their place in the list), and whether a check runs.
  static final dnsResults = ValueNotifier<Map<int, int?>>({});
  static final dnsTesting = ValueNotifier<bool>(false);

  /// Asks every DNS server of the list and chooses the one that answers fastest. Returns its name and ping.
  Future<String?> chooseBestDns({bool quiet = false}) async {
    if (dnsTesting.value) return null;
    dnsTesting.value = true;
    try {
      final times = await Future.wait([
        for (final d in dnsServers) probeDns(d.ip),
      ]);
      dnsResults.value = {for (var i = 0; i < times.length; i++) i: times[i]};
      var best = -1;
      for (var i = 0; i < times.length; i++) {
        if (times[i] != null && (best < 0 || times[i]! < times[best]!)) {
          best = i;
        }
      }
      if (best < 0) {
        if (!quiet) toast('Ни один DNS не ответил');
        return null;
      }
      setRules(state.rules.copyWith(dns: best));
      final text = '${dnsServers[best].name} · ${times[best]} мс';
      if (!quiet) {
        toast('Лучший DNS: $text. Применится при следующем подключении');
      }
      return text;
    } finally {
      dnsTesting.value = false;
    }
  }

  /// The Server mode on or off; a running core is started again with the changed config.
  Future<void> toggleHomeServer() async {
    if (state.homeServers == 0) return;
    setRules(state.rules.copyWith(homeServer: !state.rules.homeServer));
    if (state.phase != Phase.off) await restart();
  }

  /// The core started again with a changed config (a mode, the site groups), without the screen going dark: the
  /// readings stay as they were until the new ones come, and the phase goes from on to connecting, never to off.
  Future<void> restart() async {
    if (_restarting) {
      _restartQueued = true;
      return;
    }
    if (state.phase == Phase.off) return start();
    final sg = _stopGen;
    _restarting = true;
    _pinnedRestartTimer?.cancel();
    _temp = null;
    _writeTemp();
    // Transition state BEFORE awaiting stop so concurrent callers see Phase.connecting immediately,
    // while keeping previous `states` so open server sheets do not blank out during reload.
    state = state.copyWith(
      phase: Phase.connecting,
      selected: null,
      autoNow: null,
      sitesMeasured: false,
    );
    try {
      await _vpn.invokeMethod('stop');
      _stopLive();
      history?.save(force: true);
      if (sg != _stopGen) return;
      await start();
    } finally {
      _restarting = false;
      final queued = _restartQueued;
      _restartQueued = false;
      if (queued && sg == _stopGen && state.phase != Phase.off) {
        unawaited(restart());
      }
    }
  }

  /// IPv6, the DNS of the direct traffic and multiplexing, put into a config.
  static void applyNetOptions(Map<String, Object?> built, RuleSettings rules) {
    // IPv6: the way names are resolved and, when it is on, an IPv6 address on the tunnel
    (built['dns']! as Map)['strategy'] = const [
      'ipv4_only',
      'prefer_ipv4',
      'prefer_ipv6',
      'ipv6_only',
    ][rules.ipv6.clamp(0, 3)];
    if (rules.ipv6 > 0) {
      for (final i in built['inbounds']! as List) {
        if ((i as Map)['type'] == 'tun') {
          i['address'] = [...(i['address'] as List), 'fdfe:dcba:9876::1/126'];
        }
      }
    } else {
      // Pre-sniff IPv6 reject guard: when IPv6 is disabled, drop IPv6 immediately before sniffing
      // so dual-stack LTE apps do not stall waiting on IPv4-only proxies.
      final routeRules = (built['route'] as Map?)?['rules'];
      if (routeRules is List) {
        final already = routeRules.any(
          (r) => r is Map && r['ip_version'] == 6 && r['action'] == 'reject',
        );
        if (!already) {
          routeRules.insert(0, {
            'ip_version': 6,
            'action': 'reject',
            'method': 'default',
            'no_drop': true,
          });
        }
      }
    }
    // Optional TUN subnet exclusions (`route_exclude_address`)
    final excluded = validCidrs(rules.excludeCidrs);
    if (excluded.isNotEmpty) {
      for (final i in built['inbounds']! as List) {
        if ((i as Map)['type'] == 'tun') {
          i['route_exclude_address'] = excluded;
        }
      }
    }
    // the DNS server for the direct traffic: the one chosen (a valid non-loopback address) instead of the phone's own
    final direct = rules.directDns.trim();
    if (direct.isNotEmpty && isValidDnsIp(direct)) {
      final servers = (built['dns']! as Map)['servers'] as List;
      for (var i = 0; i < servers.length; i++) {
        if ((servers[i] as Map)['tag'] == 'local') {
          servers[i] = <String, String>{
            'type': 'udp',
            'tag': 'local',
            'server': direct,
          };
        }
      }
    }
    if (rules.mux) {
      // one connection to the server carries many streams (not for the servers with the Vision flow: it does not mix)
      for (final o in built['outbounds']! as List) {
        final m = o as Map;
        if (!const {
              'vless',
              'vmess',
              'trojan',
              'shadowsocks',
            }.contains(m['type']) ||
            (m['flow'] != null && '${m['flow']}'.isNotEmpty)) {
          continue;
        }
        m['multiplex'] = {
          'enabled': true,
          'protocol': const [
            'h2mux',
            'smux',
            'yamux',
          ][rules.muxProtocol.clamp(0, 2)],
          'max_streams': rules.muxStreams,
          if (rules.muxPadding) 'padding': true,
        };
      }
    }
  }

  /// Starts the tunnel. Whatever goes wrong while the config is made or the service is asked to start ends in the
  /// off state with the reason shown, never in a connecting state that does not end.
  Future<void> start() async {
    _aiFailed.clear();
    _aiFailoverBusy.clear();
    try {
      await _start().timeout(const Duration(seconds: 60));
    } catch (e) {
      state = state.copyWith(
        phase: Phase.off,
        error: 'Не удалось запустить: $e',
      );
      toast('Не удалось запустить: $e');
    }
  }

  Future<void> _start() async {
    if (state.servers.isEmpty) {
      state = state.copyWith(
        phase: Phase.off,
        error: 'Сначала загрузите подписку',
      );
      return;
    }
    state = state.copyWith(phase: Phase.connecting, error: null);
    if (await _vpn.invokeMethod<bool>('prepare') != true) {
      var blockedByAlwaysOn = false;
      try {
        blockedByAlwaysOn =
            await _vpn.invokeMethod<bool>('prepareBlockedByAlwaysOn') == true;
      } catch (_) {}
      state = state.copyWith(
        phase: Phase.off,
        error: blockedByAlwaysOn
            ? 'У другого VPN включена «Постоянная VPN» — выключите её в настройках Android'
            : 'Нет разрешения на VPN',
      );
      return;
    }
    final secret = List.generate(
      16,
      (_) => Random.secure().nextInt(16).toRadixString(16),
    ).join();
    // the DNS chosen by the best answer, if the setting says so (a few seconds at most)
    if (state.rules.dnsAuto) {
      try {
        await chooseBestDns(quiet: true).timeout(const Duration(seconds: 6));
      } catch (_) {}
    }
    var rules = state.rules;
    if (rules.superLight) {
      // Superlight: only the main page and the plain tunnel; nothing that costs memory or battery
      rules = rules.copyWith(
        siteGroups: false,
        siteGroupsLte: false,
        aiGroup: false,
        sharing: false,
        fragment: false,
        logLevel: 'error',
        ipCheck: false,
        dnsAuto: false,
      );
    }
    if (defaultTargetPlatform == TargetPlatform.windows) {
      // a computer is on one network: the servers made for the mobile one (whitelist) are not for it
      rules = rules.copyWith(byNetwork: true, siteGroupsLte: false);
    }
    // outside Russia: only the servers in Russia, for what asks for a Russian address; the groups of the services are
    // for the foreign ones, which go direct there
    final away = rules.away;
    var russia = const <Map<String, Object?>>[];
    var awayOut = ConfigBuilder.selectTag;
    _forgetOldVerdicts();
    if (away) {
      rules = rules.copyWith(
        siteGroups: false,
        siteGroupsLte: false,
        aiGroup: false,
        customApps: const [],
        byNetwork: false,
        europeOnly: false,
      );
      russia = Abroad.russian(state.servers, _countryOf, notRu: _notRu());
      final own = rules.homeServer
          ? _wireguard()
          : const <Map<String, Object?>>[];
      if (own.isNotEmpty) {
        awayOut = '${own.first['tag']}';
      } else if (russia.isEmpty) {
        awayOut = ConfigBuilder.directTag;
      }
      noRussia.value = own.isEmpty && russia.isEmpty;
      if (noRussia.value) {
        toast('Нет рабочего сервера в России: российское идёт напрямую');
      }
      _ruSeen = null;
    }
    // where the internet is closed: everything through the VPN, by the servers outside Russia
    final shut = rules.shut;
    String? shutRu;
    if (shut) {
      rules = rules.copyWith(byNetwork: false, europeOnly: false);
    }
    // the main subscription's servers (the first of those in use), preferred in the choices when there are several
    final used = state.subs.where((x) => x.enabled).toList();
    final mainTags = used.length > 1 && !rules.noMain
        ? [
            for (final e in state.providers.entries)
              if (e.value == used.first.name) e.key,
          ]
        : const <String>[];
    // one config for both networks: the service points the choice at the network's own group when it changes
    SubInfo? subOf(String tag) =>
        state.subs.where((x) => x.name == state.providers[tag]).firstOrNull;
    final chosenWifi = away
        ? (russia.isNotEmpty ? russia : Abroad.idle(state.servers, _countryOf))
        : shut
        ? Abroad.ordinary(_regionFiltered(state.servers, rules, subOf: subOf))
        : _regionFiltered(state.servers, rules, subOf: subOf);
    final chosenLte = away
        ? chosenWifi
        : shut
        ? Abroad.ordinary(
            _regionFiltered(state.servers, rules, mobile: true, subOf: subOf),
          )
        : _regionFiltered(state.servers, rules, mobile: true, subOf: subOf);
    final wifi = rules.byNetwork
        ? Networks.serversFor(chosenWifi, NetworkKind.wifi)
        : chosenWifi;
    // (mobile data: the whitelist servers, and the ordinary ones after them as the spare ones, taken when no whitelist
    // server answers)
    final mobile = rules.byNetwork
        ? Networks.mobileWithSpares(
            chosenLte,
            spare: (tag) => sparesOf(state.providers[tag]),
          )
        : chosenLte;
    final whitelistTags = [
      for (final s in mobile)
        if (Networks.isMobileOnly(s['tag']! as String)) s['tag']! as String,
    ];
    final spares =
        rules.byNetwork &&
        whitelistTags.isNotEmpty &&
        whitelistTags.length < mobile.length;
    final lteTags = spares ? whitelistTags : null;
    state = state.copyWith(
      networkTags: {
        'wifi': {for (final s in wifi) s['tag']! as String},
        'mobile': {for (final s in mobile) s['tag']! as String},
      },
    );
    final lteMargin = spares ? Networks.spareMargin : rules.priorityLte;
    // the block lists: the app's own copies (fetched now if missing or a day old), so the core starts without them
    final localLists = await RuleLists.ensure(
      _dir!,
      Rules.blockLists(rules.options),
    ).timeout(const Duration(seconds: 15), onTimeout: () => const {});
    final pinnedSet = rules.pinned.toSet();
    final autoWifi = rules.onlyPinned && pinnedSet.isNotEmpty
        ? [
            for (final s in wifi)
              if (pinnedSet.contains(s['tag'])) s,
          ]
        : null;
    // Require at least one primary mobile (БС whitelist when present) server to be starred before
    // narrowing `auto-mobile`, so starring Wi-Fi servers never evicts all БС servers via spares.
    final primaryMobile = whitelistTags.isNotEmpty
        ? whitelistTags.toSet()
        : {for (final s in mobile) s['tag']! as String};
    final autoMobile =
        rules.onlyPinned && primaryMobile.any(pinnedSet.contains)
        ? [
            for (final s in mobile)
              if (pinnedSet.contains(s['tag'])) s,
          ]
        : null;
    final allWifiTags = [for (final s in wifi) s['tag']! as String];
    final allMobileTags = [for (final s in mobile) s['tag']! as String];
    final effWifiTags = (autoWifi != null && autoWifi.isNotEmpty)
        ? [for (final s in autoWifi) s['tag']! as String]
        : allWifiTags;
    final effMobileTags = (autoMobile != null && autoMobile.isNotEmpty)
        ? [for (final s in autoMobile) s['tag']! as String]
        : allMobileTags;
    final built = Routing.apply(
      Rules.apply(
        ConfigBuilder.buildForNetworks(
          wifi: wifi,
          mobile: mobile,
          autoWifi: autoWifi,
          autoMobile: autoMobile,
          controlSecret: secret,
          logFile: '$_dir/box.log',
          logLevel: rules.logLevel,
          interval: autoInterval(rules, false),
          mobileInterval: autoInterval(rules, true),
          url: pingTarget(rules),
          tolerance: autoTolerance(rules, false),
          mobileTolerance: autoTolerance(rules, true),
          smartWifi: autoSmart(
            rules,
            false,
            memory: '$_dir/habits.json',
            pins: _writePins(rules.pinned),
          ),
          smartMobile: autoSmart(
            rules,
            true,
            memory: '$_dir/habits.json',
            pins: '$_dir/pinned.json',
          ),
          priority: mainTags,
          priorityWifi: rules.priorityWifi,
          priorityMobile: lteMargin,
          priorityMobileTags: lteTags,
        ),
        rules.options,
        wifi: effWifiTags,
        mobile: effMobileTags,
        aiWifiFallback: allWifiTags,
        aiMobileFallback: allMobileTags,
        localLists: localLists,
        priority: mainTags,
        priorityWifi: rules.priorityWifi,
        priorityMobile: lteMargin,
        priorityMobileTags: lteTags,
      ),
      list: !away && !shut && rules.routingList && !rules.global,
      blockedOnly: !away && !shut && rules.blockedOnly && !rules.global,
      testHost: Uri.parse(pingTarget(rules)).host,
      off: rules.groupsOff.toSet(),
      restDirect: rules.restDirect,
    );
    {
      // the services the home screen asks where the traffic leaves from always go through the VPN: with "only the
      // blocked through the VPN" they went direct, and the line showed the phone's own address (Russia)
      final route = built['route']! as Map<String, Object?>;
      final list = List<Object?>.of(route['rules']! as List);
      final at = list.indexWhere((r) => (r as Map)['ip_is_private'] == true);
      list.insert(at < 0 ? list.length : at, {
        'domain': [
          'api.country.is',
          'ipinfo.io',
          'ipwho.is',
          if (away) ruAddressHost,
        ],
        'action': 'route',
        'outbound': awayOut,
      });
      // AVET's own look for an update (GitHub's releases) always through the VPN: with "only the blocked through the
      // VPN" it went direct, and a mobile network with a whitelist answered with a page of its own (HTTP 618)
      // (outside Russia GitHub opens by itself)
      if (!away) {
        list.insert(at < 0 ? list.length : at, {
          'package_name': const ['app.avet'],
          'domain_suffix': const ['github.com', 'githubusercontent.com'],
          'action': 'route',
          'outbound': ConfigBuilder.selectTag,
        });
      }
      // (and its check that the server carries traffic, and the speed test: through the server they measure)
      list.insert(at < 0 ? list.length : at, {
        'package_name': const ['app.avet'],
        'domain': const ['speed.cloudflare.com'],
        'action': 'route',
        'outbound': ConfigBuilder.selectTag,
      });
      // the geo services asked where the phone itself is: always direct (they must see the phone's own address)
      list.insert(at < 0 ? list.length : at, {
        'domain': Engine.placeServices,
        'action': 'route',
        'outbound': ConfigBuilder.directTag,
      });
      route['rules'] = list;
    }
    if (away) {
      if (rules.global || awayOut == ConfigBuilder.directTag) {
        // ("Global" outside Russia: everything through the server in Russia)
        (built['route']! as Map)['final'] = awayOut;
      } else {
        Abroad.route(
          built,
          off: rules.landOff.toSet(),
          outbound: awayOut,
          testHost: Uri.parse(pingTarget(rules)).host,
        );
      }
    }
    if (shut) {
      final said = {
        for (final x in state.servers)
          if (_countryOf('${x['tag']}') == 'RU') '${x['tag']}',
      };
      final own = rules.homeServer
          ? _wireguard()
          : const <Map<String, Object?>>[];
      shutRu = Abroad.shut(
        built,
        zones: closedCountries[rules.land]!,
        said: said,
        russia: {
          for (final x in Abroad.russian(
            state.servers,
            _countryOf,
            notRu: _notRu(),
          ))
            '${x['tag']}',
        },
        // ("Global": nothing goes its own way)
        off: rules.global ? Abroad.parts.keys.toSet() : rules.landOff.toSet(),
        own: own.isEmpty ? null : '${own.first['tag']}',
        url: pingTarget(rules),
      );
      noRussia.value =
          shutRu == null &&
          !rules.global &&
          rules.landOff.length < Abroad.parts.length;
      if (noRussia.value) {
        toast('Нет рабочего сервера в России: российское идёт напрямую');
      }
    } else if (!away) {
      noRussia.value = false;
    }
    ConfigBuilder.localDnsForDirect(built);
    if (rules.appMode != 0 && rules.apps.isNotEmpty) {
      // the user's apps: listed ones go direct (1), or only listed ones go through the VPN, the rest direct (2)
      final route = built['route']! as Map<String, Object?>;
      final list = List<Object?>.of(route['rules']! as List);
      final privAt = list.indexWhere((r) => (r as Map)['ip_is_private'] == true);
      final firstRoute = list.indexWhere((r) => (r as Map)['action'] == 'route');
      final at = rules.appMode == 2 && privAt >= 0
          ? privAt + 1
          : (firstRoute < 0 ? list.length : firstRoute);
      list.insert(at, {
        'package_name': rules.apps,
        'action': 'route',
        'outbound': rules.appMode == 1
            ? ConfigBuilder.directTag
            : ConfigBuilder.selectTag,
      });
      route['rules'] = list;
      if (rules.appMode == 2) route['final'] = ConfigBuilder.directTag;
    }
    final homes = rules.homeServer
        ? _wireguard()
        : const <Map<String, Object?>>[];
    if (homes.isNotEmpty) {
      // the Server mode: the own WireGuard carries its address ranges (before the rule that sends private ranges
      // direct: a home network is private); in closed countries (`shut`) or `away + global` the outer VPN remains `final`.
      built['endpoints'] = homes;
      if (!shut) {
        final route = built['route']! as Map<String, Object?>;
        final list = List<Object?>.of(route['rules']! as List);
        final at = list.indexWhere((r) => (r as Map)['ip_is_private'] == true);
        var k = at < 0 ? list.length : at;
        for (final h in homes) {
          final cidrs = <String>[
            for (final p in (h['peers'] as List? ?? const []))
              for (final a in ((p as Map)['allowed_ips'] as List? ?? const []))
                '$a',
          ];
          if (cidrs.isEmpty) continue;
          list.insert(k++, {
            'ip_cidr': cidrs,
            'action': 'route',
            'outbound': h['tag'],
          });
        }
        route['rules'] = list;
        if (!(away && rules.global)) {
          route['final'] = ConfigBuilder.directTag;
        }
      }
    }
    if (away && !rules.global) {
      if (awayOut == ConfigBuilder.directTag) {
        (built['dns']! as Map)['final'] = 'local';
      } else {
        Abroad.dns(built, outbound: awayOut);
      }
    }
    if (defaultTargetPlatform == TargetPlatform.windows &&
        rules.games &&
        !rules.global) {
      // (what is blocked in Russia is not blocked abroad; with the own home server the provider carries nothing)
      Games.route(
        built,
        own: rules.gameFiles,
        keepBlocked: !away && !shut && homes.isEmpty,
      );
    }
    // how long a server may take to answer: the groups' tests and the connections to the servers (by network: the
    // servers made for the mobile network have the LTE time, the others the Wi-Fi's; the groups by their name)
    {
      final wifiTimeout = rules.pingTimeout.clamp(1, 120);
      final lteTimeout = rules.pingTimeoutLte.clamp(1, 120);
      for (final o in built['outbounds']! as List) {
        final m = o as Map;
        final type = '${m['type']}';
        final tag = '${m['tag']}';
        if (type == 'urltest') {
          m['test_timeout'] =
              '${tag.endsWith('-mobile') ? lteTimeout : wifiTimeout}s';
        } else if (!const {
          'selector',
          'urltest',
          'direct',
          'block',
          'dns',
        }.contains(type)) {
          final mobile = Networks.isMobileOnly(tag);
          m['connect_timeout'] =
              '${rules.byNetwork ? (mobile ? lteTimeout : wifiTimeout) : max(wifiTimeout, lteTimeout)}s';
        }
      }
    }
    // the DNS server, the tunnel's stack and routes
    final dnsOut = (built['dns']! as Map)['servers'] as List;
    for (final d in dnsOut) {
      if ((d as Map)['tag'] == 'remote') {
        final customIp = rules.dnsCustom.trim();
        final ip =
            rules.dns >= dnsServers.length && isValidDnsIp(customIp)
            ? customIp
            : dnsServers[rules.dns.clamp(0, dnsServers.length - 1)].ip;
        d['server'] = ip;
        // Yandex speaks DNS over TLS only
        final dot = dotName(ip);
        if (dot != null) {
          d['type'] = 'tls';
          d['server_port'] = 853;
          d['tls'] = {'enabled': true, 'server_name': dot};
        }
      }
    }
    if (shutRu != null) Abroad.shutDns(built, shutRu);
    for (final i in built['inbounds']! as List) {
      if ((i as Map)['type'] == 'tun') {
        i['stack'] = rules.stack;
        i['strict_route'] = rules.strict;
      }
    }
    if (rules.chain.isNotEmpty) {
      // every other server goes out through the chosen one
      final outbounds = built['outbounds']! as List;
      final known = {for (final o in outbounds) (o as Map)['tag']};
      if (known.contains(rules.chain)) {
        for (final o in outbounds) {
          final m = o as Map;
          final type = '${m['type']}';
          if (m['tag'] == rules.chain ||
              const {
                'selector',
                'urltest',
                'direct',
                'block',
                'dns',
              }.contains(type)) {
            continue;
          }
          if ((m['detour'] ?? '').toString().isEmpty) m['detour'] = rules.chain;
        }
      }
    }
    applyNetOptions(built, rules);
    ConfigBuilder.addTcpKeepAlive(built);
    ConfigBuilder.addTcpPing(built);
    if (rules.fragment) {
      for (final o in built['outbounds']! as List) {
        final tls = (o as Map)['tls'];
        if (tls is Map && tls['enabled'] == true) tls['record_fragment'] = true;
      }
    }
    if (rules.mtu > 0) {
      for (final i in built['inbounds']! as List) {
        if ((i as Map)['type'] == 'tun') i['mtu'] = rules.mtu;
      }
    }
    // (a computer has no sharing: its place is taken by the game mode)
    if (rules.sharing && defaultTargetPlatform != TargetPlatform.windows) {
      // the phone's VPN for other devices: a proxy port open on the network (they set this address as the Wi-Fi's proxy)
      (built['inbounds']! as List).add({
        'type': 'mixed',
        'tag': 'share-in',
        'listen': '0.0.0.0',
        'listen_port': rules.sharePort,
        if (rules.sharePass.isNotEmpty)
          'users': [
            {'username': 'avet', 'password': rules.sharePass},
          ],
      });
    }
    final config = jsonEncode(built);
    _runningTags = {for (final s in state.servers) '${s['tag']}'};
    // the servers' names as the screen says them: out of the screen's sight the service writes the notification itself
    File('$_dir/labels.json').writeAsStringSync(
      jsonEncode({
        for (final s in state.servers)
          '${s['tag']}': ServerName.of('${s['tag']}').label,
      }),
    );
    // Persist per-network server pools atomically so AvetService.switchNextServer never cross-contaminates Wi-Fi/LTE.
    try {
      final ntTmp = File('$_dir/network_tags.json.tmp');
      ntTmp.writeAsStringSync(
        jsonEncode({'wifi': allWifiTags, 'mobile': allMobileTags}),
      );
      ntTmp.renameSync('$_dir/network_tags.json');
    } catch (_) {}
    _dumpForAudit(built);
    // below this the core is restarted by its own memory guard again and again (the tunnel never comes up)
    final memoryMb = rules.memoryMb > 0 && rules.memoryMb < 200
        ? 200
        : rules.memoryMb;
    // kept for the start after the phone's boot (the receiver has no Dart to build it); always, so that turning the
    // setting on later finds a config to start with
    // On Android, MainActivity.kt writes `last_start.json` atomically via `.tmp` + rename.
    // Only write directly from Dart on Windows (no competing native writer).
    if (onComputer) {
      final tmp = File('$_dir/last_start.json.tmp');
      tmp.writeAsStringSync(
        jsonEncode({'config': config, 'secret': secret, 'memoryMb': memoryMb}),
      );
      tmp.renameSync('$_dir/last_start.json');
    }
    await _vpn.invokeMethod('start', {
      'config': config,
      'secret': secret,
      'memoryMb': memoryMb,
    });
    _control = Control(secret);
    _sessionSecret = secret;
    diag('start: servers=${state.servers.length}');
    var up = false;
    for (var i = 0; i < 24; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      final st = await _vpn.invokeMapMethod<String, Object?>('status');
      if (st?['error'] != null) {
        state = state.copyWith(phase: Phase.off, error: '${st!['error']}');
        return;
      }
      if (st?['running'] == true) {
        up = true;
        break;
      }
    }
    if (!up) {
      state = state.copyWith(
        phase: Phase.off,
        error: 'Превышено время запуска ядра',
      );
      return;
    }
    _answered = false;
    flows.reset();
    serverChanges.value = 0;
    state = state.copyWith(
      phase: Phase.on,
      since: DateTime.now(),
      pings: const [],
    );
    _startLive();
    _saveSession();
    if (defaultTargetPlatform == TargetPlatform.windows && !_ipForwardWarned) {
      unawaited(_checkWindowsIpForwarding());
    }
    unawaited(testAll());
    unawaited(_retryFailedSubscriptions());
    // (the phone's place, if it did not come at the launch: the new core sends the geo services direct)
    unawaited(Future<void>.delayed(const Duration(seconds: 3), _locate));
    _speedSoon();
  }

  bool _ipForwardWarned = false;

  Future<void> _checkWindowsIpForwarding() async {
    try {
      if (await _vpn.invokeMethod<bool>('ipForwarding') == true &&
          !_ipForwardWarned) {
        _ipForwardWarned = true;
        diag('warn: Windows IPEnableRouter=1');
        if (state.on) {
          state = state.copyWith(
            note:
                'В Windows включён IP forwarding — при проблемах с интернетом через VPN его стоит отключить',
          );
        }
      }
    } catch (_) {}
  }

  /// The subscriptions that did not load without the VPN, loaded again through the tunnel just after it comes up.
  Future<void> _retryFailedSubscriptions() async {
    if (_retryThroughTunnel.isEmpty) return;
    await Future<void>.delayed(const Duration(seconds: 3));
    for (final url in [..._retryThroughTunnel]) {
      if (!state.on) return;
      diag('subscription: retry through the tunnel');
      await updateSubscription(url, notify: false);
    }
  }

  String? _sessionSecret;
  DateTime _sessionSaved = DateTime.fromMillisecondsSinceEpoch(0);

  /// The session (when it began, the ping history, what the connections moved) is kept on disk: a closed app finds it
  /// again when it is opened, so the time and the pages go on instead of beginning again.
  void _saveSession() {
    final secret = _sessionSecret;
    final since = state.since;
    if (secret == null || since == null || !state.on) return;
    _sessionSaved = DateTime.now();
    try {
      File('$_dir/session.json').writeAsStringSync(
        jsonEncode({
          'secret': secret,
          'since': since.millisecondsSinceEpoch,
          'pings': state.pings,
          'flows': flows.toJson(),
        }),
      );
    } catch (_) {}
  }

  ({DateTime since, List<int?> pings})? _readSession(String secret) {
    try {
      final f = File('$_dir/session.json');
      if (!f.existsSync()) return null;
      final j = jsonDecode(f.readAsStringSync()) as Map;
      if (j['secret'] != secret) return null;
      flows.restore((j['flows'] as Map?) ?? const {});
      return (
        since: DateTime.fromMillisecondsSinceEpoch((j['since'] as num).toInt()),
        pings: [
          for (final p in (j['pings'] as List? ?? const []))
            p == null ? null : (p as num).toInt(),
        ],
      );
    } catch (_) {
      flows.reset();
      return null;
    }
  }

  /// Whether the app is on the screen. Out of sight only the slow look at the service stays (it keeps the
  /// notification true and notices when the service stops): no probes, no list of connections, no stream of traffic.
  bool _foreground = true;

  void setForeground(bool value) {
    if (value == _foreground) return;
    if (!value) {
      // out of sight: what this screen knows is put on disk, and the service's collector goes on from it
      _saveSession();
      history?.save(force: true);
      _foreground = false;
      if (state.on) _startLive();
      unawaited(_vpn.invokeMethod<void>('uiForeground', {'on': false}));
      return;
    }
    unawaited(_comeBack());
  }

  /// Whether the app works with no battery limits (true when that cannot be told).
  Future<bool> batteryFree() async {
    try {
      return await _vpn.invokeMethod<bool>('batteryFree') ?? true;
    } catch (_) {
      return true;
    }
  }

  /// Opens the system's window asking to lift the battery limits.
  Future<void> askBattery() async {
    try {
      await _vpn.invokeMethod<void>('askBattery');
    } catch (_) {}
  }

  /// Asks the phone which country it is in (it changes with the network, roaming): shown in the topology for what goes
  /// direct.
  Future<void> _loadHomeCountry() async {
    try {
      final c = await _vpn.invokeMethod<String>('homeCountry') ?? '';
      if (c.length == 2 && c != state.homeCountry) {
        state = state.copyWith(homeCountry: c);
      }
    } catch (_) {}
    try {
      final c = await _vpn.invokeMethod<String>('netCountry') ?? '';
      netCountry.value = c.length == 2 ? c : '';
      // (an answer to the offer holds for one stay: once the phone is where the routes are made for, it is forgotten)
      final r = state.rules;
      if (c.length == 2 &&
          r.landAsked.isNotEmpty &&
          r.landAsked != c &&
          c == (r.land.isEmpty ? 'RU' : r.land)) {
        setRules(r.copyWith(landAsked: ''));
      }
    } catch (_) {}
  }

  bool get batteryAsked => File('$_dir/battery_asked').existsSync();

  void markBatteryAsked() {
    try {
      File('$_dir/battery_asked').writeAsStringSync('1');
    } catch (_) {}
  }

  /// In front again: the collector saves and stops, the screen reads what it gathered and goes on from there.
  Future<void> _comeBack() async {
    if (_foreground) return;
    _foreground = true;
    // (what was seen of the connections before the time away says nothing now)
    _frontAt = DateTime.now();
    _seenConn.clear();
    _downOf.clear();
    // the phone may be elsewhere now
    unawaited(_relocate());
    if (_speedOwed) {
      _speedOwed = false;
      _speedLater(const Duration(seconds: 8));
    }
    // (the time away is not silence)
    _answerAt = DateTime.now();
    // the live look starts at once: it waited for the service's answer (the collector saving and stopping), and when
    // that answer was late or did not come the screen stood still until the app was opened anew
    if (state.on) {
      _startLive();
    } else {
      // Pick up background CONNECT (e.g., from Tasker/Routines/Tile/Widget) immediately instead of waiting for _homeTick.
      unawaited(_checkRunning());
    }
    // what the background service did meanwhile (a server taken for a while in Auto's place) is known at once: the
    // screen said "Вручную" until its first look ten seconds later
    _readTemp();
    // back after a while away (the night): is the server in use carrying traffic? Looked at once, not when some app's
    // connections are seen standing (on waking, the bypass taken in the night was silent and nothing moved).
    // Debounced and skipped if this exact server was already verified within the last 2 minutes (shade/fold blips).
    _wakeCarryTimer?.cancel();
    _wakeCarryTimer = Timer(const Duration(seconds: 6), () {
      if (!_foreground || !state.on) return;
      final cur = state.current;
      if (cur != null &&
          cur == _carriedTag &&
          DateTime.now().difference(_carriedAt) < const Duration(minutes: 2)) {
        return;
      }
      unawaited(_checkCarries(waking: true));
    });
    try {
      await _vpn
          .invokeMethod<void>('uiForeground', {'on': true})
          .timeout(const Duration(seconds: 5));
    } catch (_) {}
    if (!_foreground) return;
    if (state.on) {
      final secret = _sessionSecret;
      if (secret != null) {
        history?.load();
        final saved = _readSession(secret);
        if (saved != null) {
          state = state.copyWith(
            since: state.since ?? saved.since,
            pings: saved.pings,
            probeSeq: state.probeSeq + 1,
          );
        }
        _resolveApps();
      }
    }
  }

  void _startLive() {
    _watchLive();
    _stopLive();
    if (!_foreground) {
      _poll = Timer.periodic(
        const Duration(seconds: 30),
        (_) => unawaited(_refresh()),
      );
      // (out of sight too: there the user's other apps are what stalls)
      _carry = Timer.periodic(
        const Duration(seconds: 15),
        (_) => unawaited(_watchStall()),
      );
      return;
    }
    // Superlight: everything is looked at half as often, and what only the other pages need is not looked at; fewer
    // polls: half as often too, with everything still there
    final light = state.rules.superLight;
    final rare = state.rules.rarePolls;
    _poll = Timer.periodic(
      Duration(seconds: rare ? 10 : 5),
      (_) => unawaited(_refresh()),
    );
    _probe = Timer.periodic(
      Duration(seconds: rare ? 10 : 5),
      (_) => unawaited(_probeOnce()),
    );
    _conn = Timer.periodic(
      Duration(seconds: rare ? 8 : 2),
      (_) => unawaited(_connections()),
    );
    _carry = Timer.periodic(
      Duration(seconds: light ? 20 : 10),
      (_) => unawaited(_watchStall()),
    );
    if (!light) {
      _sites = Timer.periodic(Duration(seconds: rare ? 45 : 20), (_) {
        if (homeShown.value && _sitesFollow) unawaited(measureSites());
      });
      homeShown
        ..removeListener(_seenHome)
        ..addListener(_seenHome);
      if (_sitesFollow) {
        Timer(const Duration(seconds: 2), () => unawaited(measureSites()));
      }
    }
    final c = _control;
    if (c != null) {
      _traffic = c.traffic().listen((t) {
        // (a speed test is the app's own traffic: neither in the history nor on the screen)
        if (speed.value.running) return;
        if (!state.rules.superLight) {
          history?.traffic.add(t.up, t.down);
          history?.save();
        }
        if (t.up != state.up || t.down != state.down) {
          state = state.copyWith(up: t.up, down: t.down);
        }
      }, onError: (_) {});
    }
    // the first ping at once, once the servers are known (not after the first period)
    unawaited(_refresh().then((_) => _probeOnce()));
    unawaited(_connections());
    Timer(const Duration(seconds: 4), () => unawaited(checkIp()));
  }

  /// when the core last answered the live look (the state or the connections), and the last failure of it
  DateTime _liveAt = DateTime.now();
  String? _liveErr;
  Timer? _liveWatch;

  /// Watches the live look while the screen is in front: when the core has not answered it for a while with the VPN
  /// on, it is told in the log (which timers run, the last failure) and started again, with the core's key read anew
  /// (the screen stood still after the app came back, until it was opened anew).
  void _watchLive() {
    _liveWatch ??= Timer.periodic(const Duration(seconds: 5), (_) {
      if (!_foreground || !state.on) {
        _liveAt = DateTime.now();
        return;
      }
      final quiet = DateTime.now().difference(_liveAt);
      if (quiet < const Duration(seconds: 12)) return;
      diag(
        'live: nothing for ${quiet.inSeconds}s (poll=${_poll != null} probe=${_probe != null} conn=${_conn != null} '
        'probing=$_probing control=${_control != null}; last: ${_liveErr ?? '-'}): started again',
      );
      final secret = _runningSecret();
      if (secret != null && secret != _control?.secret) {
        _control = Control(secret);
        _sessionSecret = secret;
        diag('live: the core has another key now: taken anew');
      }
      _probing = false;
      _liveAt = DateTime.now();
      _startLive();
    });
  }

  void _stopLive() {
    _poll?.cancel();
    _probe?.cancel();
    _conn?.cancel();
    _carry?.cancel();
    _carry = null;
    _sites?.cancel();
    _speedTimer?.cancel();
    _speedTimer = null;
    _ipTimer?.cancel();
    _ipTimer = null;
    if (speed.value.running) {
      _speedCancelled = true;
      _speedClient?.close(force: true);
    }
    homeShown.removeListener(_seenHome);
    unawaited(_traffic?.cancel());
    _poll = _probe = _conn = _sites = null;
    _traffic = null;
    _probeClient?.close(force: true);
    _probeClient = null;
  }

  Future<void> _refresh() async {
    final c = _control;
    if (c == null) return;
    try {
      final st = await _vpn.invokeMapMethod<String, Object?>('status');
      if (st?['running'] != true) {
        // the service went away (stopped from the notification, or died): the screen follows it
        _stopLive();
        state = state.copyWith(
          phase: Phase.off,
          error: st?['error'] as String?,
        );
        return;
      }
      final startedAt = st?['startedAt'] as int?;
      if (startedAt != null &&
          startedAt > 0 &&
          state.on &&
          state.since?.millisecondsSinceEpoch != startedAt) {
        state = state.copyWith(
          since: DateTime.fromMillisecondsSinceEpoch(startedAt),
        );
      }
      final net = (st?['network'] as String?) ?? '';
      final network = net.isEmpty ? 'wifi' : net;
      final s = await c.state(auto: ConfigBuilder.autoFor(network));
      if (state.rules.away && _foreground) unawaited(_checkRuExit());
      if (state.on &&
          state.rules.ipCheck &&
          state.exitIp.isEmpty &&
          !_ipBusy &&
          DateTime.now().difference(_ipTried) > const Duration(seconds: 12)) {
        unawaited(checkIp());
      }
      final before = state.current;
      // (in sight for long: the phone moves with the screen on, as in a car)
      // (not in Superlight: there it is asked when the app is opened, no more)
      if (_foreground &&
          !state.rules.superLight &&
          DateTime.now().difference(_placeAt) > const Duration(minutes: 10)) {
        unawaited(_relocate());
      }
      if (network != state.network) {
        _networkChangedAt = DateTime.now();
        _speedBase = null;
        _probeClient?.close(force: true);
        _probeClient = null;
        _slowAuto.reset();
        unawaited(_loadHomeCountry());
        if (!state.rules.superLight) unawaited(_relocate());
        // another kind of network: its speed (once the servers have moved to it)
        if (state.network.isNotEmpty) _speedSoon();
      }
      state = state.copyWith(
        network: network,
        selected: s.selected,
        autoNow: s.autoNow,
        siteServers: {
          ...s.sites,
          // the AI services all go through one group
          if (s.ai != null)
            for (final x in services)
              if (x.ai) x.key: s.ai!,
        },
        states: s.servers,
      );
      // another server now (chosen by hand, or Auto moved): where the traffic leaves from has changed too
      if (before != null && state.current != null && before != state.current) {
        // Reset kept HTTP probe socket so subsequent pings measure the newly chosen server rather than the old connection.
        _probeClient?.close(force: true);
        _probeClient = null;
        _slowAuto.reset();
        // another country: its speed, ten seconds after (a minute was too long to wait for it)
        if (countryOfTag(before) != countryOfTag(state.current!)) {
          _speedLater(const Duration(seconds: 10));
        }
        serverChanges.value++;
        _serverChangedAt = DateTime.now();
        if (state.rules.superLight) _forgetSpeed();
        // a speed test running meanwhile would measure two servers and share the line with the change: stopped, asked again later
        if (speed.value.running) {
          _speedCancelled = true;
          _speedClient?.close(force: true);
        }
        state = state.copyWith(exitIp: '');
        _ipTimer?.cancel();
        _ipTimer = Timer(
          const Duration(seconds: 3),
          () => unawaited(checkIp()),
        );
      }
      _liveAt = DateTime.now();
    } catch (e) {
      _liveErr = 'refresh: $e';
    }
  }

  /// The services of the home screen.
  static const homeSites = [
    'instagram',
    'whatsapp',
    'telegram',
    'youtube',
    'claude',
    'chatgpt',
  ];

  /// The delay to each of the home screen's services, through the group made for it (multi-server mode) or the server in use.
  /// The time a request to a site takes through the tunnel, as the old app measured it: the first request opens the
  /// connection (its handshakes, the server finding the site), the second goes over it and times just the way there
  /// and back. HEAD (GET for the one that needs it), no redirects, over HTTP unless the setting says HTTPS.
  Future<int?> _siteDelay(HttpClient client, String url) async {
    final uri = Uri.parse(Engine.withScheme(state.rules, url));
    final get = uri.path.contains('cdn-cgi');
    Future<int?> once() async {
      final watch = Stopwatch()..start();
      final req = await (get ? client.getUrl(uri) : client.headUrl(uri))
          .timeout(const Duration(seconds: 5));
      req
        ..followRedirects = false
        ..persistentConnection = true;
      final res = await req.close().timeout(const Duration(seconds: 5));
      await res.drain<void>();
      return res.statusCode >= 500 ? null : watch.elapsedMilliseconds;
    }

    try {
      final first = await once();
      if (first == null) return null;
      int? second;
      try {
        second = await once();
      } catch (_) {
        second = null;
      }
      return second ?? first;
    } catch (_) {
      return null;
    }
  }

  Future<void> measureSites() async {
    final c = _control;
    if (c == null || _measuring || !state.on || speed.value.running) return;
    final r = state.rules;
    final hasMulti =
        r.aiGroup ||
        (state.network == 'mobile' ? r.siteGroupsLte : r.siteGroups);
    if ((r.style == 4 || r.style == 2) && !hasMulti) return;
    _measuring = true;
    try {
      final out = <String, int?>{};
      // a client of its own each round, so a round starts from fresh connections
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 5)
        ..findProxy = ((_) => 'DIRECT');
      try {
        await Future.wait([
          for (final k in state.rules.homeSites)
            () async {
              final url = k.startsWith('app-')
                  ? ConfigBuilder.testUrl
                  : services.firstWhere((e) => e.key == k).url;
              // the app's own request through the tunnel, not the core's delay test: that one is written into the history
              // Auto chooses by, as if it were the server's own ping, and sent Auto away from a good server
              out[k] = await _siteDelay(client, url);
            }(),
        ]);
      } finally {
        client.close(force: true);
      }
      _sitesAt = DateTime.now();
      // (the figures hold as the main one does; the check below looks at what was really measured)
      if (state.on) {
        state = state.copyWith(
          sites: {
            for (final e in out.entries)
              e.key: EngineState.steady(state.sites[e.key], e.value),
          },
          sitesMeasured: true,
        );
      }
      _retestSilent(out);
    } finally {
      _measuring = false;
    }
  }

  /// when each service's servers were last made to be compared at once (not more often than every half minute)
  final _retestedAt = <String, DateTime>{};

  /// how many rounds in a row each service has been slow (red)
  final _slowRounds = <String, int>{};

  /// per-network cooldown map of servers where an AI service was silent (`net` -> `tag` -> timestamp)
  final _aiFailed = <String, Map<String, DateTime>>{};

  /// networks currently running an active AI failover probe
  final _aiFailoverBusy = <String>{};

  /// Picks fallback candidates for an AI group when a specific AI service is silent on [bad].
  /// Excludes [autoTag], [bad], and servers still within [cooldown] in [failed], keeps relative order from [all]
  /// (which already reflects chosen AI country priority), and prefers servers with a known [delays] latency.
  static List<String> pickAiFailoverCandidates({
    required List<String> all,
    required String autoTag,
    required String? bad,
    required Map<String, DateTime> failed,
    required Map<String, int?> delays,
    required DateTime now,
    Duration cooldown = const Duration(minutes: 20),
    int limit = 4,
  }) {
    final alive = <String>[];
    final unknown = <String>[];
    for (final tag in all) {
      if (tag == autoTag || tag == bad) continue;
      final failedAt = failed[tag];
      if (failedAt != null && now.difference(failedAt) < cooldown) continue;
      if (delays[tag] != null) {
        alive.add(tag);
      } else {
        unknown.add(tag);
      }
    }
    return [...alive, ...unknown].take(limit).toList();
  }

  /// Whether a multi-server service needs an immediate group retest: silent, severely degraded (>=2000ms), or
  /// slow for two consecutive rounds.
  static bool siteNeedsRetest(int? ms, int slowRounds) =>
      ms == null || ms >= 2000 || slowRounds >= 2;

  /// Switches the AI selector (`ai-<net>`) to a working fallback when a specific AI service (such as Gemini) is silent
  /// on [badServer] even though `chatgpt.com/cdn-cgi/trace` still responds. Probes through a fresh tunnel HTTP client
  /// instead of `/proxies/{leaf}/delay` so global `auto-wifi`/`auto-mobile` delay history is never polluted.
  Future<void> _failoverAi(
    Control c, {
    required String serviceKey,
    required String serviceUrl,
    required String net,
    required String badServer,
  }) async {
    if (!_aiFailoverBusy.add(net)) return;
    final selectorTag = 'ai-$net';
    final autoTag = 'ai-auto-$net';
    try {
      final now = DateTime.now();
      final failed = _aiFailed.putIfAbsent(net, () => <String, DateTime>{});
      failed[badServer] = now;
      final all = await c.groupAll(selectorTag);
      final delays = {for (final s in state.states) s.tag: s.delay};
      final candidates = pickAiFailoverCandidates(
        all: all,
        autoTag: autoTag,
        bad: badServer,
        failed: failed,
        delays: delays,
        now: now,
      );
      if (candidates.isEmpty) {
        diag(
          'sites: $serviceKey silent on $badServer, no fallback candidate in $selectorTag',
        );
        return;
      }
      for (final cand in candidates) {
        if (!state.on ||
            c != _control ||
            (state.network == 'mobile') != (net == 'mobile')) {
          return;
        }
        await c.choose(cand, select: selectorTag);
        final probe = HttpClient()
          ..connectionTimeout = const Duration(seconds: 5)
          ..findProxy = ((_) => 'DIRECT');
        int? delay;
        try {
          delay = await _siteDelay(probe, serviceUrl);
        } finally {
          probe.close(force: true);
        }
        if (delay != null) {
          diag(
            'sites: $serviceKey silent on $badServer -> $selectorTag switched to $cand ($delay ms)',
          );
          if (state.on && c == _control) {
            state = state.copyWith(sites: {...state.sites, serviceKey: delay});
            await _refresh();
          }
          return;
        }
        failed[cand] = DateTime.now();
      }
      if (state.on && c == _control) {
        await c.choose(autoTag, select: selectorTag);
        await _refresh();
        diag(
          'sites: $serviceKey silent on all tested fallbacks in $selectorTag, kept $autoTag',
        );
      }
    } catch (_) {
    } finally {
      _aiFailoverBusy.remove(net);
    }
  }

  /// A service that did not answer through its own server, jumped to >= 2000 ms, or has been slow (red) two rounds in
  /// a row (multi-server mode): its group compares its servers now, not at its next check (up to two minutes away),
  /// and takes another one if a better one answers. Supports built-in services, the AI group, and custom apps (`app-*`).
  void _retestSilent(Map<String, int?> out) {
    final c = _control;
    if (c == null || !state.on) return;
    final lte = state.network == 'mobile';
    final multi = lte ? state.rules.siteGroupsLte : state.rules.siteGroups;
    final net = lte ? 'mobile' : 'wifi';
    final now = DateTime.now();
    var asked = false;
    for (final e in out.entries) {
      final ms = e.value;
      final slow = ms != null && ms >= state.slowAt;
      final rounds = slow ? (_slowRounds[e.key] ?? 0) + 1 : 0;
      _slowRounds[e.key] = rounds;
      final bad = siteNeedsRetest(ms, rounds);
      if (!bad || !state.siteServers.containsKey(e.key)) continue;
      final customApp = e.key.startsWith('app-');
      final svc = customApp
          ? null
          : services.where((x) => x.key == e.key).firstOrNull;
      if (!customApp && svc == null) continue;
      final ai = svc != null && svc.ai && state.rules.aiGroup;
      if (!ai && !multi) continue;
      final tag = ai ? 'ai-$net' : 'site-${e.key}-$net';
      final groupTag = ai ? 'ai-auto-$net' : tag;
      final testUrl = ai
          ? 'https://chatgpt.com/cdn-cgi/trace'
          : (customApp ? ConfigBuilder.testUrl : svc!.url);
      final last = _retestedAt[tag];
      if (last != null && now.difference(last) < const Duration(seconds: 30)) {
        continue;
      }
      _retestedAt[tag] = now;
      asked = true;
      if (ms != null) _slowRounds[e.key] = 0;
      diag(
        'sites: ${e.key} ${ms == null ? 'silent' : 'slow ($ms ms)'}, its servers compared now',
      );
      final before = state.siteServers[e.key];
      final smart = state.rules.strategy == 3;
      final groupPath =
          '/group/${Uri.encodeComponent(groupTag)}/delay?url=${Uri.encodeQueryComponent(testUrl)}&timeout=8000';
      unawaited(() async {
        try {
          await c.call('GET', groupPath);
          await _refresh();
          // Smart mode requires two consecutive rounds to leave a responding-but-slow server.
          if (smart &&
              before != null &&
              state.on &&
              c == _control &&
              state.siteServers[e.key] == before) {
            await Future<void>.delayed(const Duration(seconds: 2));
            if (state.on && c == _control) {
              await c.call('GET', groupPath);
              await _refresh();
            }
          }
          if (ai &&
              ms == null &&
              before != null &&
              state.on &&
              c == _control &&
              state.siteServers[e.key] == before) {
            await _failoverAi(
              c,
              serviceKey: e.key,
              serviceUrl: svc.url,
              net: net,
              badServer: before,
            );
          }
        } catch (_) {}
      }());
    }
    // a look again soon, through the server it is on now
    if (asked) {
      Timer(const Duration(seconds: 8), () => unawaited(measureSites()));
    }
  }

  /// The notification's second line: the server, the ping and the losses.
  Future<void> _sendNotice(int? ping) async {
    if (!state.rules.notifyInfo) return;
    final cur = state.current;
    final name = cur == null ? '' : ServerName.of(cur).label;
    final net = state.network == 'mobile' ? 'LTE' : 'Wi-Fi';
    final text = [
      if (name.isNotEmpty) name,
      if (ping != null) '$ping мс',
      if (state.loss > 0) 'потери ${state.loss.round()}%',
      net,
    ].join(' · ');
    // a changed notification costs the system (and the battery) each time: the figures alone are sent at most every
    // 20 s (a minute in Superlight); a change of the server, the network or the losses at once
    final shape = [name, state.network, state.loss > 0].join('|');
    final now = DateTime.now();
    final gap = Duration(seconds: state.rules.rarePolls ? 60 : 20);
    if (shape == _noticeShape && now.difference(_noticeAt) < gap) return;
    _noticeShape = shape;
    _noticeAt = now;
    try {
      final info = cur == null ? null : ServerName.of(cur);
      final tail = state.pings.length > 24
          ? state.pings.sublist(state.pings.length - 24)
          : state.pings;
      await _vpn.invokeMethod<void>('notice', {
        'text': text,
        'country': info?.title ?? '',
        'flag': info?.flag ?? '',
        'ping': ping,
        'loss': state.loss.round(),
        'sub': cur == null ? '' : shortSub(state.providers[cur] ?? ''),
        'pings': [for (final p in tail) p ?? -1],
      });
    } catch (_) {}
  }

  String _noticeShape = '';
  DateTime _noticeAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// The kept connection of the probes (as in the old app): a request over a connection that is already open measures
  /// the way there and back, not the handshake of a new one.
  HttpClient? _probeClient;
  String _probeUrl = '';
  bool _probeWarm = true;

  Duration get _probeTimeout => Duration(
    seconds:
        (state.network == 'mobile'
                ? state.rules.pingTimeoutLte
                : state.rules.pingTimeout)
            .clamp(2, 120),
  );

  Future<void> _headOnce(HttpClient client, String url) async {
    final req = await client.headUrl(Uri.parse(url)).timeout(_probeTimeout);
    final res = await req.close().timeout(_probeTimeout);
    await res.drain<void>();
  }

  /// The time a HEAD request to [url] takes over the kept connection through the tunnel, in ms; null: no answer.
  Future<int?> _httpDelay(String url) async {
    if (_probeClient == null || _probeUrl != url) {
      _probeClient?.close(force: true);
      _probeClient = HttpClient()
        ..connectionTimeout = _probeTimeout
        ..idleTimeout = const Duration(seconds: 30)
        ..findProxy = ((_) => 'DIRECT');
      _probeUrl = url;
      _probeWarm = true;
    }
    final client = _probeClient!;
    try {
      if (_probeWarm) {
        // the first request opens the connection (well over a second): not an answer
        _probeWarm = false;
        try {
          await _headOnce(client, url);
        } catch (_) {}
      }
      final watch = Stopwatch()..start();
      try {
        await _headOnce(client, url);
      } on HttpException {
        // a connection kept from before was closed on the way: asked once more on a fresh one
        watch
          ..reset()
          ..start();
        await _headOnce(client, url);
      }
      final ms = watch.elapsedMilliseconds;
      return ms > 0 ? ms : 1;
    } catch (_) {
      return null;
    }
  }

  /// the server whose figure is held
  String? _heldTag;

  Future<void> _probeOnce() async {
    final c = _control;
    final tag = state.current;
    if (c == null || tag == null || _probing || speed.value.running) return;
    _probing = true;
    try {
      // a probe that got no answer is asked once more before it counts as lost (one dropped packet is not a loss)
      final target = pingTarget(state.rules);
      // the app's own request through the tunnel, not the core's delay test: that one is written into the history
      // Auto chooses by, and a probe of the server in use made the choice jump from server to server
      // first: is there a network at all? With none the ping says "нет сети" at once (a probe would wait out its
      // timeout first) and nothing is asked
      var offline = false;
      try {
        offline = (await _vpn.invokeMethod<bool>('online')) == false;
      } catch (_) {}
      if (offline != state.offline) {
        final back = state.offline && !offline;
        state = state.copyWith(offline: offline);
        // the network came back: the servers were tested while there was none (their names did not even resolve) and
        // all counted as dead until the next round minutes later; they are tested again once the network has settled
        if (back) {
          Timer(const Duration(seconds: 3), () => unawaited(testAll()));
        }
      }
      if (offline) return;
      var d = await _httpDelay(target);
      d ??= await _httpDelay(target);
      if (d != null) _answered = true;
      if (c != _control || state.current != tag || speed.value.running) return;
      _rescueIfSilent(d);
      final net = state.network;
      unawaited(
        _slowAuto.check(
          c,
          d,
          url: target,
          source: tag,
          log: diag,
          avoid: _badNow,
          active: () =>
              _foreground &&
              state.on &&
              !state.offline &&
              !speed.value.running &&
              !bestRunning.value &&
              c == _control &&
              state.network == net &&
              state.current == tag &&
              ((state.selected?.startsWith('auto') ?? false) ||
                  (_temp != null && state.selected == _temp!.tag)),
          temp: () {
            final t = _temp;
            if (t == null || DateTime.now().isAfter(t.until)) return null;
            return (tag: t.tag, group: ConfigBuilder.autoFor(net));
          },
          save: (pick, group, until) {
            _temp = (tag: pick, until: until, auto: group);
            _writeTemp();
            state = state.copyWith(selected: pick);
            _probeClient?.close();
            _probeClient = null;
            unawaited(_refresh());
          },
        ),
      );
      if (!_answered) return;
      // (a probe that began before a speed test and ended in it is not counted)
      if (speed.value.running) return;
      history?.ping.add(d);
      // another server has a figure of its own
      final held = tag == _heldTag ? EngineState.steady(state.heldPing, d) : d;
      if (d != null) _heldTag = tag;
      unawaited(_sendNotice(EngineState.steady(held, d)));
      final list = [...state.pings, d];
      state = state.copyWith(
        heldPing: held,
        pings: list.length > keptPings
            ? list.sublist(list.length - keptPings)
            : list,
        probeSeq: state.probeSeq + 1,
      );
      _speedIfWorse();
    } finally {
      _probing = false;
    }
  }

  /// the probes lost in a row, and when Auto was last made to look again because of them
  int _lostInRow = 0;
  DateTime _rescuedAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// the looks Auto was made to take for the same silent server (see [_rescueIfSilent])
  int _rescues = 0;
  String? _rescuedFrom;

  /// The server in use stopped answering (three probes in a row, some ten seconds): Auto compares its servers now, not
  /// at its next check (minutes away on mobile data), and leaves for one that answers. Not more often than every half
  /// minute; a server chosen by hand is left as it is.
  /// when a probe last got its answer
  DateTime _answerAt = DateTime.now();

  void _rescueIfSilent(int? delay) {
    final now = DateTime.now();
    if (delay != null) {
      _lostInRow = 0;
      _rescues = 0;
      _answerAt = now;
      return;
    }
    _lostInRow++;
    final auto = _autoLike;
    // three probes lost, or no answer for fifteen seconds: a lost probe waits out its timeout twice (ten seconds each),
    // and three of them took a minute and a half before Auto even looked
    final silent =
        _lostInRow >= 3 ||
        now.difference(_answerAt) > const Duration(seconds: 15);
    if (!silent || !auto || !state.on || state.offline) return;
    if (now.difference(_rescuedAt) < const Duration(seconds: 20)) return;
    _rescuedAt = now;
    final current = state.current;
    if (current != null && current == _rescuedFrom) {
      _rescues++;
    } else {
      _rescues = 1;
      _rescuedFrom = current;
    }
    // Auto looked again and stayed: the server answers Auto's short test but carries nothing (a whitelist server that
    // let the test through and nothing else: Auto held it, and everything stood still). The app leaves it for the
    // fastest other one, and gives the choice back to Auto in ten minutes.
    if (_rescues >= 2 && current != null) {
      _rescues = 0;
      unawaited(_leaveSilent(current));
      return;
    }
    diag('ping: ${state.current} silent $_lostInRow probes, Auto compares now');
    unawaited(testAll());
  }

  /// The check that the server in use carries traffic, not only its pings: a small download (100 KB) through it. A
  /// whitelist server let the short test of Auto and the pings through and stalled everything bigger (Обход 2): Auto
  /// held it, and nothing loaded. When the download fails twice while the pings answer, Auto's choice leaves the server
  /// for ten minutes; a server chosen by hand is only told about.
  Timer? _carry;
  bool _carrying = false;
  String? _toldNoCarry;

  /// true: the 100 KB came; false: they did not (the connection failed or stalled); null: the host refused or limited the
  /// request (429, 5xx): that says nothing of the server, and a server must not be left for it
  Future<bool?> _downloads() async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 8)
      ..findProxy = ((_) => 'DIRECT');
    try {
      const want = 100000;
      final req = await client
          .getUrl(Uri.parse('https://speed.cloudflare.com/__down?bytes=$want'))
          .timeout(const Duration(seconds: 8));
      final res = await req.close().timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) {
        await res.drain<void>();
        return res.statusCode == 429 ||
                res.statusCode >= 500 ||
                res.statusCode == 403
            ? null
            : false;
      }
      var got = 0;
      // (read by hand: an error of the socket closed under a read, as the client is closed after, was nobody's and went to
      // the zone as "Reading from a closed socket")
      final done = Completer<void>();
      final sub = res.listen(
        (chunk) {
          got += chunk.length;
          if (got >= want && !done.isCompleted) done.complete();
        },
        onError: (_) {
          if (!done.isCompleted) done.complete();
        },
        onDone: () {
          if (!done.isCompleted) done.complete();
        },
        cancelOnError: true,
      );
      await done.future.timeout(const Duration(seconds: 6), onTimeout: () {});
      await sub.cancel();
      return got >= want;
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  /// when each connection through the VPN was first seen, and when the 100 KB were last asked for
  final Map<String, DateTime> _seenConn = {};
  final Map<String, int> _downOf = {};
  DateTime _carryAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// the server whose 100 KB last came through, and when: it is not asked again for a while (some forty checks a day,
  /// each of them on a server that was well)
  String? _carriedTag;
  DateTime _carriedAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// Looks for the sign of a stall, and only then downloads the 100 KB: apps opened connections through the server in
  /// the last minute, and nothing at all comes through it now (no connection got a byte since the last look; some of
  /// the new ones got a few KB first and then stood still: DPI lets the start of a connection through and stalls the
  /// rest). While something does come, or nothing new is asked for (the phone lies idle), nothing is downloaded.
  Future<void> _watchStall() async {
    unawaited(_checkTemp());
    final c = _control;
    final tag = state.current;
    if (c == null || tag == null || !state.on || state.offline || _carrying) {
      return;
    }
    if (speed.value.running) return;
    // (the screen is off: nobody waits for a page, and the connections that stand still are the apps' keep-alives in the night;
    // the 100 KB were downloaded some eighty times between midnight and morning for nothing)
    try {
      if (await _vpn.invokeMethod<bool>('screenOn') == false) return;
    } catch (_) {}
    List<Conn> list;
    try {
      list = Conn.parse(await c.call('GET', '/connections'));
    } catch (_) {
      return;
    }
    final now = DateTime.now();
    final ids = <String>{};
    var stuck = 0;
    var flowing = 0;
    for (final e in list) {
      if (e.direct) continue;
      ids.add(e.id);
      final first = _seenConn.putIfAbsent(e.id, () => now);
      final before = _downOf[e.id];
      _downOf[e.id] = e.down;
      if (before != null && e.down > before) flowing++;
      final age = now.difference(first);
      // (a new one, asked for in the last minute, that stopped below 32 KB)
      if (age >= const Duration(seconds: 8) &&
          age < const Duration(seconds: 70) &&
          e.up > 0 &&
          e.down < 32768 &&
          before != null &&
          e.down == before) {
        stuck++;
      }
    }
    _seenConn.removeWhere((id, _) => !ids.contains(id));
    _downOf.removeWhere((id, _) => !ids.contains(id));
    // (two or three standing still are the apps' ordinary waiting connections: some thirty checks a day found nothing)
    if (stuck < 5 || flowing > 0) return;
    if (now.difference(_frontAt) < const Duration(seconds: 30)) return;
    if (now.difference(_carryAt) < const Duration(minutes: 2)) return;
    if (tag == _carriedTag &&
        now.difference(_carriedAt) < const Duration(minutes: 10)) {
      return;
    }
    _carryAt = now;
    diag(
      'carry: $stuck new connections through $tag stand still, nothing flows: checking 100 KB',
    );
    await _checkCarries();
  }

  void _carried(String tag) {
    _carriedTag = tag;
    _carriedAt = DateTime.now();
  }

  Future<void> _checkCarries({bool waking = false}) async {
    final tag = state.current;
    if (_carrying || tag == null || !state.on || state.offline) return;
    if (speed.value.running || _control == null) return;
    // (in sight, only while the pings answer: a server that does not even answer them is the rescue's)
    if (_foreground &&
        !waking &&
        (_lostInRow > 0 || state.pings.isEmpty || state.pings.last == null)) {
      return;
    }
    _carrying = true;
    try {
      final first = await _downloads();
      if (first != false) {
        diag(
          'carry: ${first == true ? '100 KB came through' : 'no verdict'} on $tag',
        );
        if (first == true) _carried(tag);
        if (first == true && _toldNoCarry == tag) _toldNoCarry = null;
        return;
      }
      await Future<void>.delayed(const Duration(seconds: 4));
      if (state.current != tag || !state.on || state.offline) return;
      if (await _downloads() != false) {
        _carried(tag);
        diag('carry: came through at the second try on $tag');
        return;
      }
      // (the pings still answer: the server, not the network)
      if ((!waking && _foreground && _lostInRow > 0) || state.offline) return;
      final auto = _autoLike;
      diag(
        'carry: $tag answers the pings but 100 KB did not come through it twice (auto=$auto)',
      );
      if (auto) {
        await _leaveSilent(tag);
      } else if (_toldNoCarry != tag) {
        _toldNoCarry = tag;
        toast(
          '${ServerName.of(tag).label} отвечает на пинг, но не пропускает трафик. Выберите другой сервер или автовыбор',
        );
      }
    } finally {
      _carrying = false;
    }
  }

  /// the servers found carrying nothing, and when: left out of the app's own pick for ten minutes (it went from one
  /// silent bypass to another and back)
  final Map<String, DateTime> _bad = {};

  bool _badNow(String tag) {
    final at = _bad[tag];
    return at != null &&
        DateTime.now().difference(at) < const Duration(minutes: 10);
  }

  /// The server the app chose for a while instead of a silent one (and until when): Auto's choice still, not one made by
  /// hand. Kept in a file: the screen made anew (the app closed, the phone folded) lost the timer that gave the choice
  /// back to Auto, and the bypass taken for ten minutes stayed for good, as if chosen by hand, silent too.
  TempPickRecord? _temp;
  bool _checkingTemp = false;

  File? get _tempFile => _dir == null ? null : File('$_dir/temp_pick');

  /// (read anew every time: the background service writes it too)
  void _readTemp() {
    TempPickRecord? read;
    try {
      final f = _tempFile;
      final lines = f != null && f.existsSync()
          ? f.readAsLinesSync()
          : const <String>[];
      if (lines.length >= 2) {
        read = (
          tag: lines[0],
          until: DateTime.fromMillisecondsSinceEpoch(int.parse(lines[1])),
          auto: lines.length > 2 && lines[2].isNotEmpty ? lines[2] : null,
        );
      }
    } catch (_) {}
    _temp = read;
    tempPick.value = read?.tag;
  }

  void _writeTemp() {
    tempPick.value = _temp?.tag;
    try {
      final f = _tempFile;
      if (f == null) return;
      final t = _temp;
      if (t == null) {
        if (f.existsSync()) f.deleteSync();
      } else {
        f.writeAsStringSync(
          '${t.tag}\n${t.until.millisecondsSinceEpoch}\n${t.auto ?? ConfigBuilder.autoFor(state.network)}',
        );
      }
    } catch (_) {}
  }

  /// Auto chooses now: Auto itself, or a server the app took for a while in its place
  bool get _autoLike {
    if (state.selected?.startsWith('auto') ?? false) return true;
    _readTemp();
    return _temp != null && state.selected == _temp!.tag;
  }

  /// The while is over (or the user chose another): the choice goes back to Auto.
  Future<void> _checkTemp() async {
    final c = _control;
    if (_checkingTemp || !state.on || c == null) return;
    _checkingTemp = true;
    try {
      await reconcileTempPick(
        read: () {
          _readTemp();
          return _temp;
        },
        liveSelected: () async {
          if (c != _control || !state.on) return null;
          final raw = await c.call('GET', '/proxies/select');
          return raw is Map ? raw['now'] as String? : null;
        },
        onLive: (live) {
          if (state.on && c == _control && state.selected != live) {
            state = state.copyWith(selected: live);
          }
        },
        clear: () {
          _temp = null;
          _writeTemp();
        },
        fallbackAuto: (_) => ConfigBuilder.autoFor(state.network),
        chooseAuto: (target) async {
          if (!state.on || c != _control) throw StateError('inactive');
          await c.choose(target);
          if (state.on && c == _control) {
            bolted.value = null;
            state = state.copyWith(selected: target);
            _probeClient?.close();
            _probeClient = null;
            unawaited(_refresh());
          }
        },
        log: diag,
      );
    } finally {
      _checkingTemp = false;
    }
  }

  Future<void> _leaveSilent(String silent) async {
    final netBefore = state.network;
    _bad[silent] = DateTime.now();
    markBroken(_dir, silent);
    await testAll();
    if (!state.on ||
        state.network != netBefore ||
        (state.current != null && state.current != silent)) {
      return;
    }
    final pick = _fastest(except: silent);
    if (pick == null || !state.on) {
      diag('ping: $silent carries nothing, no other server answers');
      final real = {for (final x in state.servers) '${x['tag']}'};
      final mobile = state.network == 'mobile';
      final given = state.networkTags[mobile ? 'mobile' : 'wifi'];
      if (_isPinnedRestricted(mobile, given, real)) {
        toast('Избранные серверы не отвечают — проверьте список избранных');
      }
      await _giveUpRussia();
      return;
    }
    diag(
      'ping: $silent answers Auto\'s test but carries nothing: ${pick.tag} chosen for ten minutes',
    );
    await _control?.choose(pick.tag);
    await _refresh();
    _temp = (
      tag: pick.tag,
      until: DateTime.now().add(const Duration(minutes: 10)),
      auto: ConfigBuilder.autoFor(state.network),
    );
    _writeTemp();
    toast(
      '${ServerName.of(silent).label} не пропускает трафик: временно ${ServerName.of(pick.tag).label}',
    );
    unawaited(_watchBolt(pick.tag));
    Timer(
      const Duration(minutes: 10, seconds: 2),
      () => unawaited(_checkTemp()),
    );
  }

  Future<void> _connections() async {
    try {
      final c = _control;
      if (c == null) return;
      final raw = await c.call('GET', '/connections');
      final list = Conn.parse(raw);
      // the pages that use the flows and the names of the apps are not there in Superlight: not kept, not looked up
      final light = state.rules.superLight;
      if (!light) {
        flows.update(list, DateTime.now());
        // the names of the apps the core named by uid (asked once; the picture follows when they come)
        _resolveApps();
      }
      final m = raw is Map ? raw : const {};
      final nextUp = (m['uploadTotal'] as num?)?.toInt() ?? state.totalUp;
      final nextDown = (m['downloadTotal'] as num?)?.toInt() ?? state.totalDown;
      final changed =
          list.isNotEmpty ||
          state.open > 0 ||
          state.vpnBytes != flows.vpnBytes ||
          state.directBytes != flows.directBytes ||
          state.totalUp != nextUp ||
          state.totalDown != nextDown;
      if (changed) {
        state = state.copyWith(
          open: list.length,
          vpnBytes: flows.vpnBytes,
          directBytes: flows.directBytes,
          vpnConnections: list.where((e) => !e.direct).length,
          directConnections: list.where((e) => e.direct).length,
          totalUp: nextUp,
          totalDown: nextDown,
          rev: state.rev + 1,
        );
      }
      _liveAt = DateTime.now();
    } catch (e) {
      _liveErr = 'connections: $e';
    }
  }

  /// Measures every server of the network's Auto now.
  /// Always targets `auto-<net>` so nested `urltest` groups aren't probed twice or cross-networked.
  Future<void> testAll() async {
    try {
      await _control?.testAll(auto: ConfigBuilder.autoFor(state.network));
    } catch (_) {}
    await _refresh();
  }

  /// AVET Mini's Ping button: the servers of the network's Auto asked for their delay ([spares]: those of the other
  /// network's too, a list that shows them), each server waited for as long as the settings say. The figures are read
  /// as they come; the button is let go after one such wait, a long test goes on behind it.
  Future<void> pingNow({bool spares = false}) async {
    final control = _control;
    if (control == null) return;
    final mobile = state.network == 'mobile';
    final one = Duration(
      seconds: (mobile ? state.rules.pingTimeoutLte : state.rules.pingTimeout)
          .clamp(1, 120),
    );
    // (ten servers at a time: the silent ones of a round hold up the next)
    final whole = Duration(seconds: (one.inSeconds * 3).clamp(30, 180));
    final looking = Timer.periodic(
      const Duration(seconds: 2),
      (_) => unawaited(_refresh()),
    );
    final done =
        Future.wait([
          for (final network in [
            state.network,
            if (spares) mobile ? 'wifi' : 'mobile',
          ])
            control
                .testAll(auto: ConfigBuilder.autoFor(network), wait: whole)
                .catchError((_) {}),
        ]).whenComplete(() {
          looking.cancel();
          return _refresh();
        });
    await done.timeout(
      one + const Duration(seconds: 5),
      onTimeout: () => const [],
    );
  }

  /// Set while the best server is being looked for (the bolt charges).
  static final bestRunning = ValueNotifier<bool>(false);

  /// the server the bolt chose (the card says "Быстрый" while it is the one chosen); any other choice clears it
  static final bolted = ValueNotifier<String?>(null);

  /// the server the app took for a while in Auto's place (a silent one left): the screen shows Auto, not "by hand"
  static final tempPick = ValueNotifier<String?>(null);

  /// Where the phone is (its city), asked once a launch of a geo service by the phone's own address (the request goes
  /// direct, past the VPN): the point "Вы" on Atlas's map. Only the point and the city's name are kept, in memory.
  static final place = ValueNotifier<({double lat, double lon, String city})?>(
    null,
  );

  /// the geo services asked for the phone's place: always direct, in the config too
  static const placeServices = ['ipapi.co', 'get.geojs.io'];

  bool _placeBusy = false;

  /// the city the user put themselves in by hand (null: the place is found by itself)
  static final manualCity = ValueNotifier<String?>(null);

  /// the country of that city
  static String? manualCountry;

  /// Any city by its name, asked of the phone's own lookup, each with the region and country it is in; null when it
  /// cannot be asked.
  Future<List<(HomeCity, String)>?> searchCities(String query) async {
    try {
      final raw = await _vpn.invokeListMethod<Object?>('searchCity', {
        'q': query,
      });
      if (raw == null) return null;
      final seen = <String>{};
      final found = <(HomeCity, String)>[];
      for (final e in raw) {
        if (e is! Map) continue;
        final name = '${e['name']}';
        final area = '${e['area']}';
        final lat = (e['lat'] as num?)?.toDouble();
        final lon = (e['lon'] as num?)?.toDouble();
        if (lat == null || lon == null || !seen.add('$name|$area')) continue;
        found.add((
          HomeCity(name, lat, lon, '${e['c']}'.toUpperCase()),
          [
            if (area.isNotEmpty && area != name) area,
            if ('${e['country']}'.isNotEmpty) '${e['country']}',
          ].join(', '),
        ));
      }
      return found;
    } catch (_) {
      return null;
    }
  }

  File? get _manualFile =>
      _dir == null ? null : File('$_dir/place_manual.json');

  /// The city chosen before, put back on the map; true when there is one (then nothing else is asked).
  bool _manualPlace() {
    try {
      final f = _manualFile;
      if (f == null || !f.existsSync()) return false;
      final j = jsonDecode(f.readAsStringSync()) as Map;
      final city = '${j['city']}';
      final c = '${j['c'] ?? ''}';
      manualCountry = c.length == 2 ? c : cityNamed(city)?.country;
      manualCity.value = city;
      place.value = (
        lat: (j['lat'] as num).toDouble(),
        lon: (j['lon'] as num).toDouble(),
        city: city,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  /// The user's city chosen by hand, or (null) found by itself again.
  void setHomeCity(HomeCity? city) {
    try {
      if (city == null) {
        manualCountry = null;
        manualCity.value = null;
        final f = _manualFile;
        if (f != null && f.existsSync()) f.deleteSync();
        _placeFresh = false;
        unawaited(_locate());
        return;
      }
      _manualFile?.writeAsStringSync(
        jsonEncode({
          'city': city.name,
          'lat': city.lat,
          'lon': city.lon,
          'c': city.country,
        }),
      );
      manualCountry = city.country.length == 2 ? city.country : null;
      manualCity.value = city.name;
      place.value = (lat: city.lat, lon: city.lon, city: city.name);
    } catch (_) {}
  }

  /// The place from the phone itself; true when found. Asks for the coarse location once (the first time).
  Future<bool> _locateByPhone() async {
    try {
      var j = await _vpn.invokeMapMethod<String, Object?>('place');
      final asked = File('$_dir/place_asked');
      if (j == null && !asked.existsSync()) {
        asked.writeAsStringSync('1');
        final asking = await _vpn.invokeMethod<bool>('askPlace') ?? false;
        // (the answer comes when the window is closed: asked again a little later)
        for (var i = 0; asking && i < 10 && j == null; i++) {
          await Future<void>.delayed(const Duration(seconds: 2));
          j = await _vpn.invokeMapMethod<String, Object?>('place');
        }
      }
      if (j == null) return false;
      final lat = (j['lat'] as num?)?.toDouble();
      final lon = (j['lon'] as num?)?.toDouble();
      if (lat == null || lon == null) return false;
      var city = '${j['city'] ?? ''}';
      final file = File('$_dir/place.json');
      if (city.isNotEmpty) {
        // the city kept with its point: the system's lookup of a city by the point needs its own service, which a
        // network with a whitelist does not reach (the phone's point came, its city did not, and the map said "Россия")
        try {
          file.writeAsStringSync(
            jsonEncode({
              'lat': lat,
              'lon': lon,
              'city': city,
              'c': state.homeCountry.toUpperCase(),
              'day': _today(),
            }),
          );
        } catch (_) {}
      } else {
        // no city for the point: the one kept, when the phone is still near it (60 km)
        try {
          final k = jsonDecode(file.readAsStringSync()) as Map;
          final klat = (k['lat'] as num?)?.toDouble();
          final klon = (k['lon'] as num?)?.toDouble();
          final kcity = '${k['city'] ?? ''}';
          if (klat != null && klon != null && kcity.isNotEmpty) {
            final dy = (lat - klat) * 111.0;
            final dx = (lon - klon) * 111.0 * cos(lat * pi / 180);
            // (a few km: at sixty a village on the way kept naming the city the phone came back to)
            if (sqrt(dx * dx + dy * dy) < 5) city = kcity;
          }
        } catch (_) {}
      }
      place.value = (lat: lat, lon: lon, city: city);
      diag('place: from the phone, city ${city.isEmpty ? 'unknown' : 'found'}');
      // (without a city it is looked for again later, when the lookup may reach its service)
      _placeFresh = city.isNotEmpty;
      return true;
    } catch (_) {
      return false;
    }
  }

  Timer? _speedTimer;

  /// when the speed was last measured, and the usual ping since (a much worse ping measures it again)
  DateTime _speedAt = DateTime.fromMillisecondsSinceEpoch(0);
  double? _speedBase;

  static String _today() {
    final d = DateTime.now();
    return '${d.year}-${d.month}-${d.day}';
  }

  /// a test asked for while the app was out of sight: made when it is opened (two thirds of the tests ran unseen, and
  /// took the traffic for figures nobody looked at)
  bool _speedOwed = false;

  int _speedWaits = 0;
  bool _speedLimited = false;
  DateTime _speedCoolUntil = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _speedStartedAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _serverChangedAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// the test under way is stopped (the server changed): its connections are closed, nothing of it is kept
  bool _speedCancelled = false;
  HttpClient? _speedClient;

  /// whether the place was found in this launch (one kept from before is shown, but asked again once)
  bool _placeFresh = false;
  DateTime _placeAt = DateTime.now();
  DateTime _frontAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// The phone's place asked anew, not more often than every five minutes: found once a launch, it stayed the village
  /// the phone was in then, back in the city too (the app lives for days).
  Future<void> _relocate() async {
    final now = DateTime.now();
    if (now.difference(_placeAt) < const Duration(minutes: 5)) return;
    _placeAt = now;
    _placeFresh = false;
    await _locate();
  }

  /// Asks for the phone's place once (again after a start of the VPN if it did not come): an answer from another
  /// country than the phone's (asked through the tunnel of a core started before the direct rule) is not taken.
  /// Where the entry of each whitelist server is (its bridge in Russia), by the server's tag: asked once of a geo
  /// service by the entry's address (the provider's, not the user's), kept for the launch.
  static final bridges =
      ValueNotifier<Map<String, ({double lat, double lon, String city})>>({});
  final _bridgeAsked = <String>{};

  /// Asks where [tag]'s entry is, once; the answer comes into [bridges].
  Future<void> locateBridge(String tag) async {
    if (!_bridgeAsked.add(tag)) return;
    final host = state.servers
        .where((x) => '${x['tag']}' == tag)
        .map((x) => '${x['server'] ?? ''}')
        .firstOrNull;
    if (host == null || host.isEmpty) return;
    try {
      var ip = host;
      if (InternetAddress.tryParse(host) == null) {
        final found = await InternetAddress.lookup(
          host,
        ).timeout(const Duration(seconds: 6));
        if (found.isEmpty) return;
        ip = found.first.address;
      }
      // (the services that go through the VPN come first: on a mobile network with a whitelist the others do not open,
      // and the entry was then shown in Moscow whatever it was)
      for (final url in [
        'https://ipwho.is/$ip',
        'https://ipinfo.io/$ip/json',
        'https://ipapi.co/$ip/json/',
        'https://get.geojs.io/v1/ip/geo/$ip.json',
      ]) {
        final client = HttpClient()
          ..connectionTimeout = const Duration(seconds: 5);
        try {
          final req = await client
              .getUrl(Uri.parse(url))
              .timeout(const Duration(seconds: 6));
          req.headers.set('User-Agent', 'avet');
          final res = await req.close().timeout(const Duration(seconds: 6));
          final j = jsonDecode(await res.transform(utf8.decoder).join()) as Map;
          var lat = double.tryParse('${j['latitude']}');
          var lon = double.tryParse('${j['longitude']}');
          // (ipinfo.io: "55.75,37.61")
          final loc = '${j['loc'] ?? ''}'.split(',');
          if ((lat == null || lon == null) && loc.length == 2) {
            lat = double.tryParse(loc[0]);
            lon = double.tryParse(loc[1]);
          }
          if (lat == null || lon == null) continue;
          // an entry behind a CDN's name that is not in Russia is not the bridge's place: the map keeps its own
          final country = '${j['country_code'] ?? j['country'] ?? ''}'
              .toUpperCase();
          if (country.length == 2 && country != 'RU') return;
          bridges.value = {
            ...bridges.value,
            tag: (lat: lat, lon: lon, city: '${j['city'] ?? ''}'),
          };
          return;
        } catch (_) {
        } finally {
          client.close(force: true);
        }
      }
    } catch (_) {}
  }

  Future<void> _locate() async {
    if (state.rules.style == 4) return;
    if (_manualPlace()) return;
    if (_placeFresh || _placeBusy) return;
    // the phone's own place first (coarse, by the network and the satellites): the address told a city of the
    // operator's region, not the phone's. The permission is asked once; without it the address is the way
    if (await _locateByPhone()) return;
    _placeBusy = true;
    // the last place found, shown at once (and kept when the services cannot be reached, as on a network with a
    // whitelist): only the city's point and name are written, never the address
    final file = File('$_dir/place.json');
    try {
      if (file.existsSync()) {
        final j = jsonDecode(file.readAsStringSync()) as Map;
        final lat = (j['lat'] as num?)?.toDouble();
        final lon = (j['lon'] as num?)?.toDouble();
        final home = state.homeCountry.toUpperCase();
        if (lat != null &&
            lon != null &&
            (home.isEmpty || '${j['c'] ?? ''}' == home)) {
          place.value = (lat: lat, lon: lon, city: '${j['city'] ?? ''}');
          // a city found today stays for the day: a mobile operator's addresses are given out over a whole region,
          // and the city the services tell jumped (Казань, Самара) with every new address
          if ('${j['day'] ?? ''}' == _today()) {
            _placeFresh = true;
            _placeBusy = false;
            return;
          }
        }
      }
    } catch (_) {}
    try {
      for (final url in const [
        'https://ipapi.co/json/',
        'https://get.geojs.io/v1/ip/geo.json',
      ]) {
        final client = HttpClient()
          ..connectionTimeout = const Duration(seconds: 5);
        try {
          final req = await client
              .getUrl(Uri.parse(url))
              .timeout(const Duration(seconds: 6));
          req.headers.set('User-Agent', 'avet');
          final res = await req.close().timeout(const Duration(seconds: 6));
          final j = jsonDecode(await res.transform(utf8.decoder).join()) as Map;
          final lat = double.tryParse('${j['latitude']}');
          final lon = double.tryParse('${j['longitude']}');
          final country = '${j['country_code'] ?? j['country'] ?? ''}'
              .toUpperCase();
          if (lat == null || lon == null) continue;
          final home = state.homeCountry.toUpperCase();
          if (home.isNotEmpty && country.isNotEmpty && country != home) {
            continue;
          }
          place.value = (lat: lat, lon: lon, city: '${j['city'] ?? ''}');
          _placeFresh = true;
          try {
            file.writeAsStringSync(
              jsonEncode({
                'lat': lat,
                'lon': lon,
                'city': '${j['city'] ?? ''}',
                'c': country,
                'day': _today(),
              }),
            );
          } catch (_) {}
          return;
        } catch (_) {
          // the next one
        } finally {
          client.close(force: true);
        }
      }
    } finally {
      _placeBusy = false;
    }
  }

  /// How many times the server in use changed in this session (Auto moved, or one chosen by hand).
  static final serverChanges = ValueNotifier<int>(0);

  /// The last speed test through the VPN: download and upload in Mbit/s, when, and whether one runs now.
  static final speed =
      ValueNotifier<
        ({double? down, double? up, double? direct, DateTime? at, bool running})
      >((down: null, up: null, direct: null, at: null, running: false));

  /// the most a download test takes, through the tunnel and past it each
  static const _speedBytes = 15000000;

  int _boltWatch = 0;

  /// The bolt: every server is measured anew and the one with the lowest delay is chosen by hand. After it the choice is
  /// watched: when the connection through that server stops answering or gets slow three checks running, the choice
  /// goes back to Auto.
  /// Whether `onlyPinned` actually restricts the active network pool (deriving a Wi-Fi fallback pool when
  /// `networkTags` is empty after attaching to a headless service start).
  bool _isPinnedRestricted(bool mobile, Set<String>? given, Set<String> real) {
    final pinnedSet = state.rules.pinned.toSet();
    if (!state.rules.onlyPinned || pinnedSet.isEmpty) return false;
    final Set<String> basePool;
    if (given != null && given.isNotEmpty) {
      basePool = given;
    } else if (!mobile && state.rules.byNetwork) {
      final wifiOnly = {
        for (final t in real)
          if (!Networks.isMobileOnly(t)) t,
      };
      basePool = wifiOnly.isNotEmpty ? wifiOnly : real;
    } else {
      basePool = real;
    }
    if (mobile) {
      final primary = [
        for (final t in basePool)
          if (Networks.isMobileOnly(t)) t,
      ];
      return primary.isNotEmpty
          ? primary.any(pinnedSet.contains)
          : basePool.any(pinnedSet.contains);
    }
    return basePool.any(pinnedSet.contains);
  }

  /// The fastest server of the network's own that answered its last test ([except] left out); on mobile data, when no
  /// whitelist server answers, the fastest spare one (an ordinary server). Null: none answered.
  ServerState? _fastest({String? except}) {
    final real = {for (final x in state.servers) '${x['tag']}'};
    final mobile = state.network == 'mobile';
    final given = state.networkTags[mobile ? 'mobile' : 'wifi'];
    final pinnedSet = state.rules.pinned.toSet();
    final restrictPinned = _isPinnedRestricted(mobile, given, real);
    ServerState? pick;
    for (final spare in mobile ? [false, true] : [false]) {
      for (final e in state.states) {
        final d = e.delay;
        if (e.tag == except || _badNow(e.tag)) continue;
        if (!real.contains(e.tag) || d == null || d <= 0 || d >= 65000) {
          continue;
        }
        if (restrictPinned && !pinnedSet.contains(e.tag)) continue;
        if (state.rules.byNetwork &&
            Networks.isMobileOnly(e.tag) != (mobile && !spare)) {
          continue;
        }
        // (a spare one only from a subscription whose spare servers are on)
        if (spare && !sparesOf(state.providers[e.tag])) continue;
        // (only what the network's Auto was given: a country switched off is not taken by the bolt either)
        if (given != null && given.isNotEmpty && !given.contains(e.tag)) {
          continue;
        }
        if (pick == null || d < pick.delay!) pick = e;
      }
      if (pick != null) break;
    }
    return pick;
  }

  Future<void> chooseBest() async {
    if (bestRunning.value || !state.on) return;
    bestRunning.value = true;
    try {
      await Future.wait([testAll(), measureSites()]);
      await _refresh();
      final pick = _fastest();
      if (pick == null) {
        toast('Ни один сервер не ответил');
        return;
      }
      await choose(pick.tag, bolt: true);
      toast(
        'Самый быстрый: ${ServerName.of(pick.tag).label} · ${pick.delay} мс',
      );
      unawaited(_watchBolt(pick.tag));
    } catch (_) {
      // no connection: nothing to measure
    } finally {
      bestRunning.value = false;
    }
  }

  /// Re-probes only sleeping, failed, or untested servers in the active pool (long-press ⚡).
  Future<void> probeSleepingAndFailed() async {
    if (bestRunning.value || !state.on) return;
    final c = _control;
    if (c == null) return;
    final round = state.rules.rarePolls ? 4 : 2;
    final staleAfter = Duration(seconds: round * 120 + 30);
    final now = DateTime.now();
    final targets = <String>[];
    for (final e in state.shown) {
      final dead = e.delay == null || e.delay! >= 65000;
      final sleeping = e.at != null && now.difference(e.at!) >= staleAfter;
      if (dead || sleeping) targets.add(e.tag);
    }
    if (targets.isEmpty) {
      toast('Все серверы уже отвечают');
      return;
    }
    bestRunning.value = true;
    try {
      var ok = 0;
      final updated = <String, int?>{};
      for (var i = 0; i < targets.length; i += 6) {
        final chunk = targets.skip(i).take(6).toList();
        await Future.wait([
          for (final tag in chunk)
            () async {
              final d = await c.delay(tag, timeoutMs: 4000);
              updated[tag] = d;
              if (d != null && d > 0 && d < 65000) ok++;
            }(),
        ]);
      }
      final at = DateTime.now();
      final nextStates = [
        for (final s in state.states)
          if (updated.containsKey(s.tag))
            ServerState(s.tag, updated[s.tag], at)
          else
            s,
      ];
      state = state.copyWith(states: nextStates, probeSeq: state.probeSeq + 1);
      toast('Проверено ${targets.length}: ответили $ok');
    } catch (_) {
      toast('Не удалось проверить серверы');
    } finally {
      bestRunning.value = false;
    }
  }

  /// A server taken by a swipe of Atlas's deck is watched too: slow (or much slower than the fastest other one), the
  /// choice goes back to Auto.
  void watchSwiped(String tag) => unawaited(_watchBolt(tag, relative: true));

  Future<void> _watchBolt(String tag, {bool relative = false}) async {
    final id = ++_boltWatch;
    var bad = 0;
    var seen = 0;
    while (id == _boltWatch) {
      await Future<void>.delayed(const Duration(seconds: 10));
      if (id != _boltWatch || !state.on || state.selected != tag) return;
      final probes = state.pings;
      if (probes.length < 6 || probes.length == seen) continue;
      seen = probes.length;
      final recent = probes
          .sublist(probes.length - 6)
          .whereType<int>()
          .toList();
      final average = recent.isEmpty
          ? 0
          : recent.reduce((a, b) => a + b) / recent.length;
      final dead = recent.length <= 2;
      // (against the fastest of the others: twice as slow and by more than a little)
      final best = state.answering
          .where((e) => e.tag != tag && e.delay! > 0)
          .map((e) => e.delay!)
          .fold<int?>(null, (a, b) => a == null || b < a ? b : a);
      final lagging =
          relative && best != null && average > best * 2 && average - best > 80;
      bad = (dead || average >= state.slowAt || lagging) ? bad + 1 : 0;
      if (bad < 3) continue;
      await choose(ConfigBuilder.autoFor(state.network));
      toast(
        dead
            ? 'Сервер перестал отвечать: вернул автовыбор'
            : 'Сервер тормозит: вернул автовыбор',
      );
      return;
    }
  }

  Future<void> choose(String tag, {bool bolt = false}) async {
    bolted.value = bolt ? tag : null;
    diag('choose: $tag${bolt ? ' (bolt)' : ''}, was ${state.selected}');
    // shown at once (the screen waited for the core's answer and the next look: "Вручную" stayed on and was tapped again)
    state = state.copyWith(selected: tag);
    // Any explicit user choice (Auto or manual) clears a temporary SlowAuto pick so it is never reverted later.
    _temp = null;
    _writeTemp();
    await _control?.choose(tag);
    // a server picked by hand is a strong sign of the country the user wants: the smart choice learns from it
    if (!tag.startsWith('auto')) {
      _habitEvent(
        country: countryOfTag(tag),
        group: ConfigBuilder.autoFor(state.network),
      );
    }
    _probeClient?.close();
    _probeClient = null;
    await _refresh();
    if (state.on) unawaited(_probeOnce());
    // (and once more a moment later: the core may answer with the old choice for a moment after a change)
    Timer(const Duration(milliseconds: 800), () {
      if (state.on) unawaited(_refresh());
    });
  }

  /// What the core is told of the user's choices (it reads the file when it next looks): the countries picked by hand, and
  /// the reset of what was learned. Each event has an id that only grows; the core takes each once.
  void _habitEvent({
    String country = '',
    String group = '',
    bool reset = false,
  }) {
    try {
      final f = File('$_dir/habit_events.json');
      var events = <Object?>[];
      if (f.existsSync()) {
        events =
            ((jsonDecode(f.readAsStringSync()) as Map)['events'] as List?) ??
            [];
      }
      if (!reset && (country.isEmpty || group.isEmpty)) return;
      events.add({
        'id': DateTime.now().millisecondsSinceEpoch,
        if (reset) 'reset': true else ...{'g': group, 'c': country},
      });
      if (events.length > 30) events = events.sublist(events.length - 30);
      f.writeAsStringSync(jsonEncode({'events': events}));
    } catch (_) {}
  }

  /// Forgets what the smart choice has learned of the countries.
  void resetHabits() {
    _habitEvent(reset: true);
    try {
      File('$_dir/habits.json').deleteSync();
    } catch (_) {}
    toast('Обучение сброшено');
  }
}

/// The two-letter country code from the flag in a server's name ('' when there is none): what the smart choice counts by.
String countryOfTag(String tag) {
  final codes = <int>[];
  for (final r in tag.runes) {
    if (r >= 0x1F1E6 && r <= 0x1F1FF) {
      codes.add(0x41 + r - 0x1F1E6);
      if (codes.length == 2) return String.fromCharCodes(codes);
    } else if (codes.isNotEmpty) {
      codes.clear();
    }
  }
  return '';
}
