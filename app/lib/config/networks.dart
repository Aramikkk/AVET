/// The phone's network the VPN runs on: each has its own servers.
enum NetworkKind { wifi, mobile }

/// Which servers go with which network: on mobile data the whitelist ones (made to work where only allowed sites
/// open), on Wi-Fi the regular ones.
abstract final class Networks {
  // (providers call them differently: "БС", "белые списки", "LTE Only", "антиглушилка", "обход")
  static final _mobileOnly = RegExp(
    // (every case of "белые списки": "для белых списков", "белого списка"; "white-list", "white_list" too)
    r'lte\s*only|lte\s*#|(^|[^а-яё])бс([^а-яё]|$)|бел(ые|ый|ых|ым|ыми|ого|ому|ом)\s+спис|white[\s_-]*list|антиглуш|(^|[^а-яё])обход',
    caseSensitive: false,
    unicode: true,
  );

  /// Whether a server (by its name) is a whitelist one, for mobile data only.
  static bool isMobileOnly(String tag) => _mobileOnly.hasMatch(tag);

  /// The servers for [kind]. A network with none of its own gets all of them, so there is always something to connect
  /// to.
  static List<Map<String, Object?>> serversFor(
    List<Map<String, Object?>> servers,
    NetworkKind kind,
  ) {
    final own = [
      for (final s in servers)
        if (isMobileOnly(s['tag']! as String) == (kind == NetworkKind.mobile))
          s,
    ];
    return own.isEmpty ? servers : own;
  }

  /// Mobile data's servers: the whitelist ones first, then the ordinary ones as the spare ones (taken only when no
  /// whitelist server answers, see [spareMargin]). Without whitelist servers: all of them.
  /// [spare]: whether an ordinary server may be a spare one (its subscription's switch; all of them when null).
  static List<Map<String, Object?>> mobileWithSpares(
    List<Map<String, Object?>> servers, {
    bool Function(String tag)? spare,
  }) {
    final whitelist = [
      for (final s in servers)
        if (isMobileOnly(s['tag']! as String)) s,
    ];
    if (whitelist.isEmpty) return servers;
    return [
      ...whitelist,
      for (final s in servers)
        if (!isMobileOnly(s['tag']! as String) &&
            (spare?.call(s['tag']! as String) ?? true))
          s,
    ];
  }

  /// How much faster than the whitelist servers a spare one has to be to be chosen on mobile data: so much that it is
  /// chosen only when none of them answers.
  static const spareMargin = 3000;
}
