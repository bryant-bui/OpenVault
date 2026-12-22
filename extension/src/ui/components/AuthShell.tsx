import type { ReactNode } from "react";
import { OpenVaultLogo } from "./OpenVaultLogo.js";

interface AuthShellProps {
  eyebrow?: string;
  title: string;
  description: string;
  heroIcon?: ReactNode;
  heroTopAction?: ReactNode;
  heroNote?: ReactNode;
  heroFooter?: ReactNode;
  contentTopRight?: ReactNode;
  shellClassName?: string;
  children: ReactNode;
}

/**
 * Group 1 shell from the Stitch Extension layout (5/12 hero + 7/12
 * content at 760x580), rendered entirely with the Android design system:
 * solid accent hero, static dot pattern, Be Vietnam Pro, Twotone icons,
 * flat surfaces, no gradients / grey borders / drop shadows.
 */
export function AuthShell({
  eyebrow,
  title,
  description,
  heroIcon,
  heroTopAction,
  heroNote,
  heroFooter,
  contentTopRight,
  shellClassName,
  children,
}: AuthShellProps) {
  return (
    <div className={`ov-auth-shell ${shellClassName ?? ""}`}>
      <section className="ov-auth-hero" aria-label={title}>
        <div className="ov-auth-hero-brand">
          <OpenVaultLogo variant="light" size={34} />
          <span>OpenVault</span>
          {heroTopAction ?? (eyebrow ? <span className="ov-auth-hero-eyebrow">{eyebrow}</span> : null)}
        </div>
        <div className="ov-auth-hero-copy">
          {heroIcon ? <div className="ov-auth-hero-icon">{heroIcon}</div> : null}
          <h1>{title}</h1>
          <p>{description}</p>
          {heroNote ? <div className="ov-auth-hero-note">{heroNote}</div> : null}
        </div>
        {heroFooter ? <div className="ov-auth-hero-footer">{heroFooter}</div> : null}
      </section>
      <section className="ov-auth-content ov-scroll">
        {contentTopRight ? <div className="ov-auth-content-top">{contentTopRight}</div> : null}
        {children}
      </section>
    </div>
  );
}
