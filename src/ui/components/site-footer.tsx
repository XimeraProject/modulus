import { Image, LangLink } from '@modulus-learning/host-tanstack-start/framework/index'
import type { Locale } from '@modulus-learning/host-tanstack-start/i18n/i18n-config'
import logoWhite from '@modulus-learning/host-tanstack-start/images/logo/modulus-logo-white.svg'

/**
 * This installation's site footer, used everywhere outside admin: the public
 * layout renders it directly, and `src/routes/__root.tsx` passes it as
 * `siteFooter` so the packaged sign-in and signed-in layouts render it too. It
 * lays out the Modulus logo and a short text notice: who to contact for guides
 * under the logo, and beside them the privacy policy the site follows, with
 * links to the accessibility and cookies pages.
 *
 * The signed-in area is the `protected` theme context, which OSU's public-scoped
 * CSS does not reach, so style this with package tokens and utilities only.
 */

const linkClass = 'text-white underline underline-offset-2 hover:no-underline'

function Logo({ lng }: { lng: Locale }) {
  return (
    <LangLink prefetch={false} href="/" lng={lng} aria-label="Modulus home">
      <Image src={logoWhite} width={170} alt="Modulus" />
    </LangLink>
  )
}

function ContactNotice() {
  return (
    <p>
      For instructor and administrator guides, contact{' '}
      <a className={linkClass} href="mailto:ximera@math.osu.edu">
        ximera@math.osu.edu
      </a>
      .
    </p>
  )
}

function PolicyNotice({ lng }: { lng: Locale }) {
  return (
    <p>
      This site follows The Ohio State University{' '}
      <a
        className={linkClass}
        href="https://it.osu.edu/privacy/university-privacy-statement"
        target="_blank"
        rel="noopener noreferrer"
      >
        privacy statement
        <span className="sr-only"> (opens in a new tab)</span>
      </a>
      . See also the Modulus{' '}
      <LangLink className={linkClass} href="/accessibility" lng={lng}>
        accessibility statement
      </LangLink>{' '}
      and{' '}
      <LangLink className={linkClass} href="/cookies" lng={lng}>
        cookies information
      </LangLink>
      .
    </p>
  )
}

function RecaptchaNotice() {
  return (
    <p>
      This site is protected by reCAPTCHA and the Google{' '}
      <a
        href="https://policies.google.com/privacy"
        className={`ext ${linkClass}`}
        target="_blank"
        rel="noopener nofollow noreferrer"
      >
        Privacy Policy
      </a>{' '}
      and{' '}
      <a
        href="https://policies.google.com/terms"
        className={`ext ${linkClass}`}
        target="_blank"
        rel="noopener nofollow noreferrer"
      >
        Terms of Service
      </a>{' '}
      apply.
    </p>
  )
}

export function SiteFooter({ lng, sticky = false }: { lng: Locale; sticky?: boolean }) {
  return (
    <div className={`bottom-0 left-0 z-10 w-full overflow-hidden${sticky ? ' sticky' : ''}`}>
      {/*
        --osu-chrome exists only on public pages (and sign-in, which shares their context). In
        the signed-in area it is undefined, so fall back to the packaged footer's canvas colour.
      */}
      <footer className="w-full min-w-full bg-[color:var(--osu-chrome,var(--canvas-800))] px-[18px] pt-10 pb-8 md:px-8 xl:px-12">
        <div className="mx-auto max-w-[1200px] text-white">
          <div className="grid gap-4 text-white/80 lg:grid-cols-2 lg:gap-16">
            <div className="flex flex-col items-start gap-3">
              <Logo lng={lng} />
              <ContactNotice />
            </div>
            <div className="lg:pt-2">
              <PolicyNotice lng={lng} />
            </div>
          </div>

          <div className="mt-10 border-t border-white/25 pt-6 text-[0.85em] text-white/80">
            <div className="lg:max-w-[70%]">
              <RecaptchaNotice />
            </div>
          </div>
        </div>
      </footer>
    </div>
  )
}
