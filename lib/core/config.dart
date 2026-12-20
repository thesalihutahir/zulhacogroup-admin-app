/// Where the website lives. Override at build time: --dart-define=SITE_URL=https://example.com
const siteUrl = String.fromEnvironment('SITE_URL', defaultValue: 'https://zulhacogroup.vercel.app');

/// The build number baked in by CI (--build-number). The site can ask for a newer one through /api/app/config.
const appBuild = int.fromEnvironment('APP_BUILD', defaultValue: 0);

Uri site(String path, [Map<String, String>? query]) =>
    Uri.parse(siteUrl).replace(path: path, queryParameters: query == null || query.isEmpty ? null : query);
