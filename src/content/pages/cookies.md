---
title: "Cookies"
summary: "The cookies the OSU installation of Modulus sets, and what each one is for."
---

# Cookies

Last updated: December 15, 2026

This page lists every cookie that this installation of Modulus at [osu.modulus-learning.org](https://osu.modulus-learning.org/) sets in your browser, and what each one is for. Modulus sets only the cookies it needs to sign you in securely and to remember your language. It sets no advertising, analytics, or tracking cookies. The only third-party cookie comes from Google reCAPTCHA, which protects the sign-in and sign-up pages.

## What cookies are

A cookie is a small text file that a website asks your browser to store. The browser sends it back with later requests to the same site, which is how a site knows that two requests come from the same signed-in person. A session cookie is removed when you close your browser. A persistent cookie stays until it expires or you delete it.

## Cookies this site sets

If you only read the public pages, Modulus sets no cookie unless you change the language.

| Cookie | Purpose | Set when | Expires |
| --- | --- | --- | --- |
| `user_session` | Keeps you signed in. It holds a signed token with your Modulus user ID, your display name, your permissions, and an identifier for this sign-in, which lets Modulus end it when you sign out. | You open an activity from Carmen, or sign in. | About 10 minutes. It is renewed while you remain signed in. |
| `user_refresh` | Renews `user_session` without asking you to sign in again. | You open an activity from Carmen, or sign in. | When you close your browser, or 30 days after you signed in if you chose **Remember me**. A sign-in from Carmen ends at most 48 hours after you open the activity; open it from Carmen again to continue. |
| `state-…` | Protects the launch from Carmen. It confirms that the launch that arrives is the one your browser started. | Carmen starts a Learning Tools Interoperability (LTI) launch. | After 2 minutes, or as soon as the launch completes. |
| `oauth-github-state`, `oauth-google-state` | Protects a sign-in through GitHub or Google from forgery. | You choose **GitHub** or **Google** on the sign-in page. | When you close your browser. |
| `lng` | Remembers the language you chose, English or Spanish. | You change the language. | After 1 year. |

The sign-in and launch cookies are strictly necessary: without them Modulus cannot tell who you are or pass your score to the Carmen gradebook. They are marked `HttpOnly`, so scripts on the page cannot read them, and `Secure`, so your browser sends them only over an encrypted connection. The `lng` cookie is a preference cookie and holds only `en` or `es`.

When you sign out, Modulus ends the sign-in on its server as well as removing these cookies, so a copy of a sign-in cookie stops working too. Changing your password ends every sign-in on your account.

Because these cookies are either strictly necessary or record a choice you made, Modulus does not show a cookie banner. The reCAPTCHA cookie described below is also used only for security.

### Cookies and Carmen

Carmen opens Modulus and Ximera activities inside a Carmen page. To a browser, that makes the Modulus sign-in cookies third-party cookies, even though they are used only to sign you in. If your browser blocks third-party cookies, an activity may fail to open from Carmen. Allow cookies for `osu.modulus-learning.org`, or open the activity in a new tab.

### Cookies for administrators

The administration site is a separate site, used only by the staff who operate this installation. It sets `admin_session` and `admin_refresh`, which work as `user_session` and `user_refresh` do, except that an administrator's sign-in ends at most 7 days after it began, even with **Remember me**. It also sets a short-lived `flash` cookie that carries a confirmation message, such as "saved", to the next page.

## Other browser storage

Modulus also keeps two values in your browser's own storage. Neither is sent to the server.

| Key | Where | Purpose |
| --- | --- | --- |
| `theme` | Local storage | Remembers that you chose the light or dark theme. Until you choose, Modulus follows your device's setting and stores nothing. |
| `tsr-scroll-restoration-…` | Session storage | Remembers how far you had scrolled, so the **Back** button returns you to the same place. It is cleared when you close the tab. |

On a Ximera activity page, the Modulus agent stores `modulus_activity_context` and `modulus_oauth_session` in that page's browser storage. They hold the course term the activity was opened for and the temporary values that connect the activity to Modulus. They hold no email address, password, or student ID.

## Google reCAPTCHA

The sign-in and sign-up pages are protected by Google reCAPTCHA, which helps tell people apart from automated programs that guess passwords or create fake accounts. Those pages load a script from Google, and Google may set this cookie:

| Cookie | Set by | Purpose | Expires |
| --- | --- | --- | --- |
| `_GRECAPTCHA` | Google | Lets reCAPTCHA assess whether a sign-in or sign-up attempt comes from a person. | After about 6 months. |

reCAPTCHA is not loaded on the public pages, and it is not used when you open an activity from Carmen, so most learners never meet it. Google's use of the information reCAPTCHA collects is covered by the [Google Privacy Policy](https://policies.google.com/privacy) and [Terms of Service](https://policies.google.com/terms). The [Privacy Policy](/privacy-policy) says more about what is sent to Google.

## Analytics and other third parties

This installation runs no analytics. Apart from reCAPTCHA on the sign-in and sign-up pages, it loads no third-party scripts, fonts, advertising, or social media widgets. Fonts are served from this site.

## Your choices

You can delete or block cookies in your browser's settings. If you block the sign-in cookies, you will not be able to sign in or open activities from Carmen. If you block the reCAPTCHA script or its cookie, you may not be able to sign in or sign up with a password. If you delete the `lng` cookie, the site returns to the language your browser asks for.

## Related pages

- The [Privacy Policy](/privacy-policy) describes the information Modulus stores and how it is used.
- The [Terms of Use](/terms-of-use) set out the rules for using this site.
- The University's [Cookie Statement](https://it.osu.edu/privacy/cookie-statement) describes how Ohio State uses cookies across its websites.

## Contact

Send questions about this page to the Ximera team at [ximera@math.osu.edu](mailto:ximera@math.osu.edu).
