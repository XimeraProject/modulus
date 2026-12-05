---
title: "Privacy Policy"
summary: "How the OSU installation of Modulus collects, uses, and protects personal information."
---

# Privacy Policy

**Draft.** This page is awaiting review by The Ohio State University.

Last updated: December 6, 2026

This policy describes the information that the Ohio State University installation of Modulus at [osu-app.modulus-learning.org](https://osu-app.modulus-learning.org/) collects, why it collects it, and who can see it. It is for learners and instructors who use Modulus through Carmen, and for anyone who visits this site.

Modulus is operated by the Ximera team in the Department of Mathematics at The Ohio State University. The responsible contact is Bart Snapp. This policy supplements the [University Privacy Statement](https://it.osu.edu/privacy/university-privacy-statement), which also applies to this site.

## Summary

- Modulus runs no analytics, advertising, or tracking. The only third-party service a browser contacts is Google reCAPTCHA, on the sign-in and sign-up pages.
- If you only read the public pages, Modulus does not ask who you are. The web server keeps a technical log, described below, for security and troubleshooting.
- If you use Modulus through Carmen, it stores your name, your email address, and your progress on Ximera activities, so that your score can reach the Carmen gradebook.
- Ximera activity pages never receive your email address, your student ID, or your Carmen gradebook data.
- Ohio State does not sell personal information.

## Information Modulus collects

### When you visit the public pages

Modulus does not use analytics or tracking technologies on the public pages, and it sets no cookie unless you change the language. See [Cookies](/cookies).

Like most web servers, the server writes a log entry for each request. An entry holds the Internet Protocol (IP) address the request came from, the date and time, the page requested, the page that linked to it, and the browser's description of itself. These logs are used to keep the service secure and to diagnose faults. They are not used to build a profile of any visitor, and they are deleted after 90 days.

### When you open an activity from Carmen

Carmen is Ohio State's Canvas learning management system. When you open a Ximera activity from a Carmen course, Carmen sends Modulus a signed launch message over Learning Tools Interoperability (LTI) 1.3. Modulus stores:

| Information | Why Modulus stores it |
| --- | --- |
| Your name | To show instructors whose progress they are looking at, and to greet you by name. |
| Your email address | To recognize your account, and to let instructors find one another when they share an assignment. |
| An identifier that Carmen assigns to you for this tool | To match later launches to the same account, and to tell Carmen whose score is being returned. |
| Whether you launched as a learner or an instructor | To decide what you are allowed to see. |
| The academic term of the course, with its start and end dates | To keep work from different terms separate. |
| The gradebook column the activity belongs to | To return your score to the right place. |

Carmen includes other details in the launch message, such as your Carmen login name and the course name. Modulus reads the message but does not store those details.

### As you work on an activity

| Information | Why Modulus stores it |
| --- | --- |
| Your progress on each activity, as a number from 0 to 1 | To report your score to Carmen and to show it to your instructor. |
| A dated history of how that progress changed | To let instructors see how an assignment was used over time. |
| The saved state of the activity page, such as your answers so far | To restore your work when you return. |

### When you sign in

Modulus records the date and time of each sign-in, the method used, and whether it succeeded. For a sign-in with a password it also records the IP address. For a launch from Carmen it does not.

### When you use the sign-in or sign-up page

The sign-in and sign-up pages are protected by Google reCAPTCHA, which helps stop automated programs from guessing passwords and creating fake accounts. When you open one of those pages, your browser loads a script from Google. Google receives your IP address and information about your browser and device, and about how you interact with the page, and may set a cookie. Google returns a score that tells Modulus how likely the attempt is to come from a person. Modulus uses that score only to decide whether to accept the attempt.

reCAPTCHA is not loaded on the public pages and is not used when you open an activity from Carmen. Google's use of this information is covered by the [Google Privacy Policy](https://policies.google.com/privacy) and [Terms of Service](https://policies.google.com/terms).

### If you create an account directly

Most people reach Modulus from Carmen and never create an account. If you sign up on this site, Modulus stores the name and email address you give, a one-way hash of your password, and the fact that you agreed to the Terms of Use. Modulus cannot read your password.

### If you administer this installation

Administrator accounts hold a name, an email address, and a hashed password. Administrator sign-ins are written to the application log with the IP address.

## Information Modulus does not collect

Modulus does not collect your Ohio State student ID, your date of birth, your Social Security number, payment details, or your location. It does not read your Carmen gradebook, your other coursework, or your grades in other tools.

## How the information is used

Modulus uses the information above only to:

- open the activity you asked for and restore your saved work;
- pass your score to the Carmen gradebook;
- show instructors the progress of learners on the assignments they manage;
- send the account emails described below;
- keep the service secure and find faults.

Modulus does not use your information for advertising or marketing, and it does not use it to train artificial intelligence models.

## Who can see it

**Your instructors.** Instructors can see the names and progress of learners on the assignments they manage. Instructors who share an assignment can see one another's names and email addresses.

**Ximera activity pages.** Modulus keeps learner data on its side of the boundary. An activity page receives an opaque user ID, your display name, the activity context (the activity itself and the academic term), and your normalized scores. It never receives your email address, your student ID, or gradebook data from Carmen.

**Carmen.** Modulus returns your score to Carmen with the identifier Carmen assigned to you, the score, whether the activity is complete, and the time.

**Administrators.** The staff who operate this installation can see account and progress records in order to support it.

**Service providers.** This installation is hosted on Amazon Web Services in the United States, and account emails are sent through Amazon Simple Email Service. These providers process data on the University's behalf and may not use it for their own purposes. Google provides reCAPTCHA on the sign-in and sign-up pages and handles the information it collects there under its own privacy policy, as described above.

**When the law requires it.** Ohio State is a public institution, and its records may be subject to the Ohio Public Records Act. Student education records are protected from release under that Act by the Family Educational Rights and Privacy Act (FERPA). The University may also disclose information when a court order or other law requires it.

## Email

Modulus sends email only about your account: a verification code when you sign up or change your email address, and a welcome message when an account is created. It sends no newsletters or marketing email.

## Student records and FERPA

Your progress and scores in Modulus are education records under FERPA. The University handles them as it handles your other education records, and its Institutional Data policy governs how staff may use them. FERPA gives you the right to inspect your education records and to ask for corrections. The United States Department of Education describes those rights at [studentprivacy.ed.gov/ferpa](https://studentprivacy.ed.gov/ferpa).

## How long information is kept

| Information | Kept for |
| --- | --- |
| Web server and application logs | 90 days |
| Database backups | 7 days |
| Unfinished sign-ups and launch records | 1 hour |
| Unconfirmed requests to change an email address | 24 hours |
| Accounts, progress, progress history, and saved activity state | Until an administrator deletes the account |
| Sign-in records | Kept after an account is deleted, without the name or email address |

The University has not yet set a fixed retention period for accounts and progress records in Modulus. Until it does, they are kept so that instructors can refer to past terms, and are subject to the University's records retention schedules.

## Security

All traffic to this site is encrypted. Passwords are stored only as one-way hashes, sign-in cookies cannot be read by scripts on the page, and access to the database is limited to the staff who operate the installation. No system can guarantee complete security. If you believe your account has been misused, contact the Ximera team at once.

## Children

Modulus is intended for Ohio State students and instructors. It is not directed at children under 13, and it does not knowingly collect information from them outside a University course.

## Your choices and requests

- To see or correct the information Modulus holds about you, or to ask for your account to be deleted, write to the Ximera team at the address below. Some records must be kept as University records and cannot be deleted on request.
- To control cookies, see [Cookies](/cookies).
- To raise a privacy concern with the University, write to [privacy@osu.edu](mailto:privacy@osu.edu).

## Links to other sites

This site links to Ximera, Carmen, and other websites. Each has its own privacy practices, and this policy does not cover them.

## Changes to this policy

When this policy changes, the new version is published on this page with a new date. A change that affects how learner information is used will also be announced on this site before it takes effect.

This policy describes how this installation works. It is not intended to create contractual or legal rights.

## Contact

Ximera team, Department of Mathematics, The Ohio State University  
100 Math Tower, 231 West 18th Avenue, Columbus, OH 43210-1174  
[ximera@math.osu.edu](mailto:ximera@math.osu.edu)
