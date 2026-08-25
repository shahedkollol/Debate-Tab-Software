/// Builds the absolute URL for an in-app route — the thing you paste into a
/// group chat or an email to a judge.
///
/// Exists because handing someone a bare path is not enough information. The
/// old judge-link dialog copied `/judge/{id}/{token}` and told the user to
/// append it to their site's URL, which produced a link that loaded the app and
/// then dropped the recipient on the login screen, because the app was on
/// go_router's default hash strategy and nothing was reading the path.
/// `main.dart` now calls `usePathUrlStrategy()`, so paths are real URLs — but
/// the fix belongs in one function rather than at each call site.
///
/// [route] must be an in-app path starting with `/`, exactly as it appears in
/// `app_router.dart`.
///
/// Assumes the app is served from the root of its host, which is what
/// `firebase.json` does (`build/web` with a `**` → `/index.html` rewrite). A
/// deployment under a sub-path would need the base href folded in here.
String shareableLink(String route) {
  assert(route.startsWith('/'), 'shareableLink expects an in-app path: $route');

  final base = Uri.base;

  // Off the web there is no address bar to quote, and `Uri.base.origin` throws
  // for a non-http scheme. The path alone is the honest answer.
  if (base.scheme != 'http' && base.scheme != 'https') return route;

  // Read the strategy actually in force rather than assuming the path form.
  // Under the hash strategy the route lives in the fragment, so a fragment
  // beginning with `/` means `usePathUrlStrategy()` is not in effect - which is
  // recoverable here, and silently broken links if it were assumed away.
  final usesHashStrategy = base.fragment.startsWith('/');

  return usesHashStrategy ? '${base.origin}/#$route' : '${base.origin}$route';
}
