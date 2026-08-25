# Debate Tab Soft

## 1. Project Title
Debate Tab Soft

## 2. Project Overview
This project is a Flutter + Firebase application designed for debate tournament tabulation and administration. It helps organizers manage tournaments, participants, rounds, draws, ballots, standings, and public results in a structured digital system.

The project is built for a university course and focuses on practical tournament management features such as:
- Login and user authentication
- Tournament setup
- Participant management
- Draw generation
- Ballot entry and verification
- Standings and break calculations
- Public tournament reporting

## 3. Aim of the Project
The main goal of the project is to simplify debate tournament administration by replacing manual paper-based processes with a digital system. The application supports tournament organisers in managing all competition-related data in one place, while also allowing the public to view release-ready results without needing an account.

## 4. Technology Used
The application uses:
- Flutter for the mobile/web frontend
- Firebase Authentication for user login and registration
- Firestore as the database
- Firebase Security Rules for access control and role verification

This combination allows the app to be scalable, real-time, and modern for managing live tournament data.

## 5. Features Implemented

### 5.1 Login System
The app includes a login flow for users.

Logic:
- Users can sign up from the login page.
- The app creates a Firebase Auth account.
- A matching Firestore user document is created under `/users/{uid}`.
- The document stores details such as:
  - email
  - display name
  - role
  - tournamentIds

Role-based logic is enforced in `firestore.rules`:
- `tournamentAdmin` is the normal organiser role.
- `superAdmin` is a higher role with privileged access.

This means users are not allowed to create themselves as super-admins through the app. Instead, the first super-admin must be promoted manually in the Firebase console.

### 5.2 Registration and Tournament Creation
When a user signs up, the app creates all of the following together:
- Firebase Auth account
- user record in Firestore
- tournament record
- preliminary round setup

This ensures that each organiser immediately has a tournament to manage.

The key idea is that every created tournament is linked to the user who created it.

### 5.3 Role Management
The system uses role-based authorization.

Roles in the app:
- `tournamentAdmin`: can manage a tournament they own or are assigned to
- `superAdmin`: has access to all tournaments and account management

The logic is implemented through Firestore security rules. These rules determine whether a user can read, write, create, update, or delete specific data.

Example:
- A signed-in user can read their own user document.
- A super-admin can read all users.
- Only admins of a tournament can manage that tournament's data.

### 5.4 Participant Management
The Participants section allows admins to manage:
- Institutions
- Teams
- Adjudicators
- Team speakers

The app allows organisers to add and remove these entities through a simple interface.

Logic:
- Institutions are stored as a collection under a tournament.
- Teams are linked to an institution.
- Speakers belong to a specific team.
- Adjudicators can be assigned scores and linked to conflicts or ballot roles.

This structure gives the system a tournament-specific data model.

### 5.5 Draw Generation
The app supports managing rounds and drawing debates.

Logic:
- Rounds are created under a tournament.
- Teams are assigned to debates according to tournament rules.
- Debate assignments are stored in Firestore.
- Venue and adjudicator allocation are also managed within the tournament lifecycle.

The draw logic ensures that debates are structured and can later be scored.

### 5.6 Ballot Entry and Verification
This is a major feature of the project.

Ballot workflow:
- Adjudicators or assigned users input scores for debates.
- Ballots are submitted under each debate document.
- The system stores team scores, speaker scores, and confirmation status.
- Admins can verify ballots before they count toward standings.

This ensures that results are not processed until they are checked and approved.

### 5.7 Standings and Ranking
The app includes standings logic for calculating tournament rankings.

The system uses published standings snapshots to compute:
- Team standings
- Speaker standings
- Break rankings

Logic:
- Confirmed ballots are read from each debate.
- Ranking is calculated from team scores and speaker scores.
- Standings are recomputed on demand by the admin.
- Results can be published publicly when ready.

This makes tournament results consistent and transparent.

### 5.8 Break and Elimination Management
The app includes break-system logic where selected teams advance based on standings or break results.

Break features include:
- selecting teams from standings
- determining top performers
- preparing elimination rounds
- generating break results

This is useful for tournaments that require advance criteria.

### 5.9 Public Access / Reporting System
The system has a public area where people can view results without logging in.

Public pages include:
- tournament directory
- public draws
- standings
- break results

Logic:
- Public data is intentionally read-only.
- Sensitive admin data remains protected by Firestore rules.
- Only released results are available to the public.

This is a reporting feature because it lets tournament information be displayed to spectators, teams, and organisers without exposing admin controls.

### 5.10 Admin Dashboard and Navigation
The app provides role-specific navigation through a drawer and multiple pages.

Admin features include:
- tournament setup
- participants
- motions
- standings
- ballot verification
- account management

This organizes the app into clear sections for easier control and operation.

## 6. System Logic (How the App Works)

### Step 1: User Signs In
A user enters email and password on the login screen.

If valid, Firebase Auth authenticates the user and gives a UID.

### Step 2: User Record Is Checked
The system checks whether a Firestore user document exists for the UID.

If the user is newly registered, it creates the required user data and tournament record.

### Step 3: Role Is Verified
The Firestore rules check the role field before allowing data access.

This protects important collections such as:
- `/tournaments/{tid}`
- `/users/{uid}`
- adjudicator data
- ballot data
- standings snapshots

### Step 4: Tournament Data Is Managed
Once inside the app, the organiser can:
- create or update tournament info
- add institutions and teams
- add adjudicators
- generate rounds and debates
- upload and manage motions

### Step 5: Ballots Are Recorded
Adjudicators enter scores.

These ballots are saved under the debate document and can be confirmed or verified by admins.

### Step 6: Results Are Calculated
Standings are recalculated using ballot information and then stored in snapshots.

Public pages read the released results, not raw data.

### Step 7: Reporting Layer Shows Results
The reporting system is built on top of standings snapshots and released data.

This means the public sees only approved results while admins continue to manage the private competition details.

## 7. Firestore Security Rules Logic
The project uses Firestore rules to enforce security.

Important rules in the system:
- only super-admins can promote users or manage accounts
- only tournament admins can manage a tournament's data
- tournament creation requires valid ownership
- public access is limited to released data

This is important because it prevents unauthorized users from editing tournament information or seeing private data.

## 8. Login and Reporting System Explanation

### Login System
The login system validates registered users and provides access to different parts of the app depending on the role.

It prevents unauthorised access and ensures that every action is tied to a valid authenticated user.

### Reporting System
The reporting system works by collecting tournament results and converting them into readable outputs such as:
- standings tables
- public rankings
- break results
- ballot verification summaries

The system separates private operations from public reporting, which makes it professional and secure.

## 9. Project Structure Overview
The codebase follows a clear structure:
- `lib/data` – models and repositories
- `lib/features` – screens and UI logic
- `lib/core` – common widgets and reusable Bloc logic
- `firestore.rules` – security rules
- `README.md` – project overview and setup information

This modular structure makes the system easier to maintain and expand.

## 10. Online Resources Used
The project references general learning sources such as:
- W3Schools
- YouTube tutorials on Flutter and Firebase
- Stack Overflow discussions
- GitHub examples and code references

These sources helped in learning:
- Flutter UI development
- Firebase setup and authentication
- Firestore database structure
- app state and navigation logic

## 11. Future Enhancements
The system can be improved further with the following enhancements:

1. Better user profile management
   - Add profile editing, password reset, and profile picture support.

2. Enhanced reporting dashboard
   - Add charts, PDF export, and printable reports.

3. More advanced break logic
   - Add custom break criteria and elimination algorithms.

4. Better adjudicator assignment logic
   - Support conflict matching and balanced panel assignments.

5. Notifications and reminders
   - Send emails or in-app alerts for results, deadlines, and round updates.

6. More secure and scalable architecture
   - Add API-level validation and stronger role-based workflows.

7. Improved public interface
   - Add better styling, mobile responsiveness, and result filters.

## 12. Conclusion
The Debate Tab Soft project is a practical tournament management system that demonstrates the use of Flutter and Firebase in a real-world application. It combines user authentication, role management, participant handling, draw generation, ballots, standings, and public reporting in one complete solution.

The system is especially useful for debate competitions because it reduces manual work, improves accuracy, and keeps the tournament data structured and transparent.

This project shows the understanding of:
- system design
- login system
- reporting system
- database integration
- user roles and access management

## 13. Final Summary
This project demonstrates how modern web/mobile applications can manage live competition workflows using Firebase-backed logic and Flutter UI. It is not just a login or reporting tool; it is a complete tournament management ecosystem designed for debate tabulation.
