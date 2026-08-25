import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/adjudicator/presentation/adjudicator_home_page.dart';
import '../../features/adjudicators/application/adjudicator_providers.dart';
import '../../features/auth/application/auth_providers.dart';
import '../../features/auth/domain/app_user.dart';
import '../../features/auth/domain/tournament_role.dart';
import '../../features/auth/presentation/login_page.dart';
import '../../features/auth/presentation/public_session_gate.dart';
import '../../features/auth/presentation/register_page.dart';
import '../../features/auth/presentation/splash_page.dart';
import '../../features/availability/presentation/availability_page.dart';
import '../../features/break_stage/presentation/break_category_page.dart';
import '../../features/break_stage/presentation/break_page.dart';
import '../../features/participants/presentation/participants_page.dart';
import '../../features/participants/presentation/team_form_page.dart';
import '../../features/public/presentation/public_home_page.dart';
import '../../features/public/presentation/public_tournament_page.dart';
import '../../features/tournaments/presentation/tournament_dashboard_page.dart';
import '../../features/tournaments/presentation/tournament_form_page.dart';
import '../../features/tournaments/presentation/tournament_list_page.dart';
import '../../features/venues/presentation/venues_page.dart';
import '../../features/motions/presentation/motions_page.dart';
import '../../features/adjudicators/presentation/adjudicators_page.dart';
import '../../features/adjudicators/presentation/adjudicator_form_page.dart';
import '../../features/draw/presentation/rounds_page.dart';
import '../../features/draw/presentation/draw_page.dart';
import '../../features/draw/presentation/allocation_page.dart';
import '../../features/feedback/domain/adjudicator_feedback.dart';
import '../../features/feedback/presentation/feedback_form_page.dart';
import '../../features/feedback/presentation/feedback_page.dart';
import '../../features/ballots/presentation/ballots_page.dart';
import '../../features/ballots/presentation/ballot_form_page.dart';
import '../../features/ballots/presentation/ballots_index_page.dart';
import '../../features/judge/presentation/judge_home_page.dart';
import '../../features/standings/presentation/standings_page.dart';

/// Centralizes all role-based routing. This is the piece that replaces the
/// wireframe's "tap a role button" screen: it decides where a signed-in
/// user lands based on the role stored in Firestore, not on user input.
final appRouterProvider = Provider<GoRouter>((ref) {
  // Listenable that notifies go_router to re-evaluate `redirect` whenever
  // auth state or the user's profile changes.
  final refreshListenable = _GoRouterRefreshStream(ref);

  return GoRouter(
    initialLocation: '/',
    refreshListenable: refreshListenable,
    routes: [
      GoRoute(path: '/', builder: (context, state) => const SplashPage()),
      GoRoute(path: '/login', builder: (context, state) => const LoginPage()),
      GoRoute(path: '/register', builder: (context, state) => const RegisterPage()),
      GoRoute(path: '/admin', builder: (context, state) => const TournamentListPage()),
      // Literal path registered before the :id route below, so "new"
      // resolves here instead of being captured as a tournament id.
      GoRoute(
        path: '/admin/tournaments/new',
        builder: (context, state) => const TournamentFormPage(),
      ),
      GoRoute(
        path: '/admin/tournaments/:id',
        builder: (context, state) {
          return TournamentDashboardPage(tournamentId: state.pathParameters['id']!);
        },
      ),
      GoRoute(
        path: '/admin/tournaments/:id/edit',
        builder: (context, state) {
          return TournamentFormPage(tournamentId: state.pathParameters['id']);
        },
      ),
      GoRoute(
        path: '/admin/tournaments/:id/participants',
        builder: (context, state) {
          return ParticipantsPage(tournamentId: state.pathParameters['id']!);
        },
      ),
      // Literal "new" registered before the :teamId route, same reasoning
      // as /admin/tournaments/new above.
      GoRoute(
        path: '/admin/tournaments/:id/participants/teams/new',
        builder: (context, state) {
          return TeamFormPage(tournamentId: state.pathParameters['id']!);
        },
      ),
      GoRoute(
        path: '/admin/tournaments/:id/participants/teams/:teamId/edit',
        builder: (context, state) {
          return TeamFormPage(
            tournamentId: state.pathParameters['id']!,
            teamId: state.pathParameters['teamId'],
          );
        },
      ),
      GoRoute(
        path: '/admin/tournaments/:id/venues',
        builder: (context, state) {
          return VenuesPage(tournamentId: state.pathParameters['id']!);
        },
      ),
      GoRoute(
        path: '/admin/tournaments/:id/adjudicators',
        builder: (context, state) {
          return AdjudicatorsPage(tournamentId: state.pathParameters['id']!);
        },
      ),
      GoRoute(
        path: '/admin/tournaments/:id/adjudicators/new',
        builder: (context, state) {
          return AdjudicatorFormPage(tournamentId: state.pathParameters['id']!);
        },
      ),
      GoRoute(
        path: '/admin/tournaments/:id/adjudicators/:adjudicatorId/edit',
        builder: (context, state) {
          return AdjudicatorFormPage(
            tournamentId: state.pathParameters['id']!,
            adjudicatorId: state.pathParameters['adjudicatorId'],
          );
        },
      ),
      GoRoute(
        path: '/admin/tournaments/:id/standings',
        builder: (context, state) {
          return StandingsPage(tournamentId: state.pathParameters['id']!);
        },
      ),
      GoRoute(
        path: '/admin/tournaments/:id/motions',
        builder: (context, state) {
          return MotionsPage(tournamentId: state.pathParameters['id']!);
        },
      ),
      GoRoute(
        path: '/admin/tournaments/:id/feedback',
        builder: (context, state) {
          return FeedbackPage(tournamentId: state.pathParameters['id']!);
        },
      ),
      GoRoute(
        path: '/admin/tournaments/:id/feedback/:adjudicatorId',
        builder: (context, state) {
          return AdjudicatorFeedbackPage(
            tournamentId: state.pathParameters['id']!,
            adjudicatorId: state.pathParameters['adjudicatorId']!,
          );
        },
      ),
      GoRoute(
        path: '/admin/tournaments/:id/break',
        builder: (context, state) {
          return BreakPage(tournamentId: state.pathParameters['id']!);
        },
      ),
      GoRoute(
        path: '/admin/tournaments/:id/break/:categoryId',
        builder: (context, state) {
          return BreakCategoryPage(
            tournamentId: state.pathParameters['id']!,
            categoryId: state.pathParameters['categoryId']!,
          );
        },
      ),
      GoRoute(
        path: '/admin/tournaments/:id/ballots',
        builder: (context, state) {
          return BallotsIndexPage(tournamentId: state.pathParameters['id']!);
        },
      ),
      GoRoute(
        path: '/admin/tournaments/:id/draw',
        builder: (context, state) {
          return RoundsPage(tournamentId: state.pathParameters['id']!);
        },
      ),
      GoRoute(
        path: '/admin/tournaments/:id/draw/:roundId',
        builder: (context, state) {
          return DrawPage(
            tournamentId: state.pathParameters['id']!,
            roundId: state.pathParameters['roundId']!,
          );
        },
      ),
      GoRoute(
        path: '/admin/tournaments/:id/draw/:roundId/allocate',
        builder: (context, state) {
          return AllocationPage(
            tournamentId: state.pathParameters['id']!,
            roundId: state.pathParameters['roundId']!,
          );
        },
      ),
      GoRoute(
        path: '/admin/tournaments/:id/draw/:roundId/availability',
        builder: (context, state) {
          return AvailabilityPage(
            tournamentId: state.pathParameters['id']!,
            roundId: state.pathParameters['roundId']!,
          );
        },
      ),
      GoRoute(
        path: '/admin/tournaments/:id/draw/:roundId/ballot/:debateId',
        builder: (context, state) {
          return BallotsPage(
            tournamentId: state.pathParameters['id']!,
            roundId: state.pathParameters['roundId']!,
            debateId: state.pathParameters['debateId']!,
          );
        },
      ),
      GoRoute(
        path: '/admin/tournaments/:id/draw/:roundId/ballot/:debateId/new',
        builder: (context, state) {
          return BallotFormPage(
            tournamentId: state.pathParameters['id']!,
            roundId: state.pathParameters['roundId']!,
            debateId: state.pathParameters['debateId']!,
          );
        },
      ),
      GoRoute(
        path: '/adjudicator',
        builder: (context, state) => const AdjudicatorHomePage(),
      ),
      // Everything below is reachable with no account, so each builder is
      // wrapped in PublicSessionGate: it establishes an anonymous Firebase
      // session before the page's first Firestore read, which is what lets
      // firestore.rules require isSignedIn() on tournament structure instead
      // of `allow read: if true`. The gate is per-route rather than a
      // ShellRoute so that a deep link straight to a judge ballot gets it too.
      GoRoute(
        path: '/public',
        builder: (context, state) => const PublicSessionGate(child: PublicHomePage()),
      ),
      GoRoute(
        path: '/public/:slug',
        builder: (context, state) {
          return PublicSessionGate(
            child: PublicTournamentPage(slug: state.pathParameters['slug']!),
          );
        },
      ),
      // The anonymous session here is emphatically not the judge's identity -
      // it only satisfies "some session exists" for reads. Identity still comes
      // entirely from the token matching the adjudicator's stored
      // privateUrlToken, checked inside JudgeHomePage/BallotFormPage and
      // independently by isValidJudgeToken() in firestore.rules on write.
      GoRoute(
        path: '/judge/:adjudicatorId/:token',
        builder: (context, state) {
          return PublicSessionGate(
            child: JudgeHomePage(
              adjudicatorId: state.pathParameters['adjudicatorId']!,
              token: state.pathParameters['token']!,
            ),
          );
        },
      ),
      GoRoute(
        path: '/judge/:adjudicatorId/:token/ballot/:roundId/:debateId',
        builder: (context, state) {
          // tournamentId isn't in this URL - BallotFormPage derives which
          // tournament from the adjudicator's own tournamentRef in a real
          // flow, but it currently expects it directly, so this route
          // resolves it via the adjudicator lookup first.
          return PublicSessionGate(
            child: _JudgeBallotRoute(
              adjudicatorId: state.pathParameters['adjudicatorId']!,
              token: state.pathParameters['token']!,
              roundId: state.pathParameters['roundId']!,
              debateId: state.pathParameters['debateId']!,
            ),
          );
        },
      ),
      GoRoute(
        path: '/judge/:adjudicatorId/:token/feedback/:roundId/:debateId/:targetId',
        builder: (context, state) {
          return PublicSessionGate(
            child: _JudgeFeedbackRoute(
              adjudicatorId: state.pathParameters['adjudicatorId']!,
              token: state.pathParameters['token']!,
              roundId: state.pathParameters['roundId']!,
              debateId: state.pathParameters['debateId']!,
              targetId: state.pathParameters['targetId']!,
            ),
          );
        },
      ),
    ],
    redirect: (context, state) {
      // registeredUserProvider, not authStateChangesProvider: the anonymous
      // session PublicSessionGate creates must read as signed OUT here. It has
      // no users/{uid} profile, so treating it as signed in would park a
      // spectator on the splash screen forever waiting for a profile that
      // never arrives - and worse, a visitor who once opened /public would
      // afterwards be redirected away from /login as "already signed in".
      final authState = ref.read(registeredUserProvider);
      final goingTo = state.matchedLocation;

      // Firebase hasn't reported initial auth state yet: stay on splash.
      if (authState.isLoading) return goingTo == '/' ? null : '/';

      final firebaseUser = authState.valueOrNull;

      // Signed out: /login, /register, /public (including /public/{slug} -
      // the whole point of the tab site is that a competitor can open it from
      // a link with no account) and /judge (private-URL ballot submission -
      // no account involved at all) are reachable.
      if (firebaseUser == null) {
        if (goingTo == '/login' ||
            goingTo == '/register' ||
            goingTo.startsWith('/public') ||
            goingTo.startsWith('/judge')) {
          return null;
        }
        return '/login';
      }

      // Signed in but on splash/login/register: send to the right home once
      // we know the profile. While it's still loading, park on splash.
      final profileState = ref.read(currentUserProfileProvider);
      if (profileState.isLoading) return goingTo == '/' ? null : '/';

      final profile = profileState.valueOrNull;
      final homeForRole = _homeRouteFor(profile);

      if (goingTo == '/' || goingTo == '/login' || goingTo == '/register') {
        return homeForRole;
      }

      // /admin is now the tournament picker, open to any signed-in account -
      // creating a tournament is how someone gets their first admin role at
      // all, so this can't be admin-gated the way it used to be under the
      // single-global-role model. Which specific tournaments someone can
      // *edit* is checked inside TournamentDashboardPage/TournamentFormPage
      // via profile.isAdminOf(tournamentId), and enforced for real by
      // firestore.rules - not here.
      //
      // /adjudicator is different: nothing to show someone with zero
      // adjudicator/team roles anywhere, so redirect rather than admit them
      // to an empty screen.
      if (goingTo.startsWith('/adjudicator') &&
          !(profile?.tournamentRoles.values.any(
                (r) => r.role == UserRole.adjudicator || r.role == UserRole.team,
              ) ??
              false)) {
        return homeForRole;
      }

      return null;
    },
  );
});

String _homeRouteFor(AppUser? profile) {
  if (profile == null) return '/admin';
  if (profile.hasOnlyNonAdminRoles) return '/adjudicator';
  return '/admin';
}

/// Resolves tournamentId from the adjudicator (their tournamentRef) before
/// handing off to the normal BallotFormPage, since the /judge URL only
/// carries adjudicatorId, not tournamentId. Re-verifies the token here too
/// - not just trusting that JudgeHomePage already checked it, since this
/// route could be reached directly.
class _JudgeBallotRoute extends ConsumerWidget {
  const _JudgeBallotRoute({
    required this.adjudicatorId,
    required this.token,
    required this.roundId,
    required this.debateId,
  });

  final String adjudicatorId;
  final String token;
  final String roundId;
  final String debateId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final adjudicatorAsync = ref.watch(adjudicatorByIdFutureProvider(adjudicatorId));

    return adjudicatorAsync.when(
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (error, _) => Scaffold(body: Center(child: Text('Could not load your link.\n$error'))),
      data: (adjudicator) {
        if (adjudicator == null || adjudicator.privateUrlToken != token) {
          return const Scaffold(
            body: Center(child: Text('This link is invalid or has been replaced.')),
          );
        }
        return BallotFormPage(
          tournamentId: adjudicator.tournamentRef,
          roundId: roundId,
          debateId: debateId,
          judgeAdjudicatorId: adjudicatorId,
          judgeToken: token,
        );
      },
    );
  }
}

/// Same token check as _JudgeBallotRoute, for the same reason: this URL can
/// be reached directly, so it can't assume JudgeHomePage already validated
/// the link. tournamentId comes from the *submitting* adjudicator's
/// tournamentRef, which is also what scopes the feedback document.
class _JudgeFeedbackRoute extends ConsumerWidget {
  const _JudgeFeedbackRoute({
    required this.adjudicatorId,
    required this.token,
    required this.roundId,
    required this.debateId,
    required this.targetId,
  });

  final String adjudicatorId;
  final String token;
  final String roundId;
  final String debateId;
  final String targetId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final adjudicatorAsync = ref.watch(adjudicatorByIdFutureProvider(adjudicatorId));

    return adjudicatorAsync.when(
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (error, _) =>
          Scaffold(body: Center(child: Text('Could not load your link.\n$error'))),
      data: (adjudicator) {
        if (adjudicator == null || adjudicator.privateUrlToken != token) {
          return const Scaffold(
            body: Center(child: Text('This link is invalid or has been replaced.')),
          );
        }
        return FeedbackFormPage(
          tournamentId: adjudicator.tournamentRef,
          targetAdjudicatorId: targetId,
          roundId: roundId,
          debateId: debateId,
          source: FeedbackSource.adjudicator,
          sourceAdjudicatorId: adjudicatorId,
          judgeToken: token,
          onSubmitted: () => context.go('/judge/$adjudicatorId/$token'),
        );
      },
    );
  }
}

/// Bridges Riverpod's provider stream updates into something go_router's
/// `refreshListenable` (a plain ChangeNotifier) can listen to.
class _GoRouterRefreshStream extends ChangeNotifier {
  _GoRouterRefreshStream(this._ref) {
    // The raw provider on purpose, even though `redirect` reads the
    // registered-only view: this is a superset, so an anonymous sign-in
    // notifies too. Harmless (redirect recomputes to the same answer) and it
    // keeps the listen from missing a transition that matters, e.g. an
    // anonymous session being replaced by a real login.
    _ref.listen(authStateChangesProvider, (_, __) => notifyListeners());
    _ref.listen(currentUserProfileProvider, (_, __) => notifyListeners());
  }

  final Ref _ref;
}
