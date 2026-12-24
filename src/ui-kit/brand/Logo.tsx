interface LogoMarkProps {
  size?: number;
  /** Draw on a rounded-square app-icon tile instead of a bare mark. */
  tile?: boolean;
  title?: string;
  /** Play the short three-part assembly loop (respects reduced-motion preferences). */
  animated?: boolean;
}

/**
 * Learivo's modular L mark: three independent, balanced shapes.
 * Keep the geometry identical across app, favicon and generated brand assets.
 */
export function LogoMark({
  size = 32,
  tile = false,
  title = "Learivo",
  animated = false,
}: LogoMarkProps) {
  // prettier-ignore — keep the authored SVG geometry and animation markup stable.
  return (
    <svg
      width={size}
      height={size}
      viewBox="0 0 64 64"
      role="img"
      aria-label={title}
      className={animated ? "learivo-logo-mark is-animated" : "learivo-logo-mark"}
    >
      {tile && (
        <>
          <defs>
            <linearGradient id="learivo-logo-tile" x1="0" y1="0" x2="1" y2="1">
              <stop offset="0" stopColor="#6366F1" />
              <stop offset="1" stopColor="#4F46E5" />
            </linearGradient>
          </defs>
          <rect width="64" height="64" rx="16" fill="url(#learivo-logo-tile)" />
        </>
      )}
      <g fill={tile ? "#FFFFFF" : "var(--lv-accent, #6366F1)"}>
        <path
          className="logo-piece logo-piece--upright"
          d="M18 10h7a4 4 0 0 1 4 4v24l-7 5-8-5V14a4 4 0 0 1 4-4Z"
        />
        <path
          className="logo-piece logo-piece--base"
          d="M17 43h29a5 5 0 0 1 5 5v2a5 5 0 0 1-5 5H22a5 5 0 0 1-5-5z"
        />
        <circle className="logo-piece logo-piece--node" cx="47" cy="21" r="6" />
      </g>
      {animated && (
        <style>{`
          .learivo-logo-mark .logo-piece { transform-box: fill-box; }
          .learivo-logo-mark.is-animated .logo-piece--upright {
            transform-origin: 50% 100%;
            animation: learivo-upright 1.8s cubic-bezier(.2,.75,.25,1) infinite;
          }
          .learivo-logo-mark.is-animated .logo-piece--base {
            transform-origin: 0% 50%;
            animation: learivo-base 1.8s cubic-bezier(.2,.75,.25,1) infinite;
          }
          .learivo-logo-mark.is-animated .logo-piece--node {
            transform-origin: center;
            animation: learivo-node 1.8s cubic-bezier(.2,.75,.25,1) infinite;
          }
          @keyframes learivo-upright {
            0%, 12%, 78%, 100% { transform: translate(0,0) rotate(0); }
            35%, 55% { transform: translate(-3px,-4px) rotate(-7deg); }
          }
          @keyframes learivo-base {
            0%, 12%, 78%, 100% { transform: translate(0,0) rotate(0); }
            35%, 55% { transform: translate(4px,3px) rotate(5deg); }
          }
          @keyframes learivo-node {
            0%, 12%, 78%, 100% { transform: translate(0,0) scale(1); }
            35%, 55% { transform: translate(4px,-5px) scale(.88); }
          }
          @media (prefers-reduced-motion: reduce) {
            .learivo-logo-mark.is-animated .logo-piece { animation: none !important; }
          }
        `}</style>
      )}
    </svg>
  );
}

export function LogoLoader({
  size = 44,
  label = "Loading",
}: {
  size?: number;
  label?: string;
}) {
  // prettier-ignore — keep the compact loader markup stable.
  // prettier-ignore — keep the compact wordmark markup stable.
  return (
    <span
      className="inline-flex flex-col items-center gap-2"
      role="status"
      aria-label={label}
    >
      <LogoMark size={size} animated title={label} />
      <span className="sr-only">{label}</span>
    </span>
  );
}

export function LogoWordmark({ size = 28 }: { size?: number }) {
  return (
    <span
      className="inline-flex items-center gap-2"
      style={{ fontFamily: "var(--lv-font-heading)" }}
    >
      <LogoMark size={size} />
      <span
        style={{
          fontSize: size * 0.72,
          fontWeight: 750,
          letterSpacing: "-0.035em",
        }}
      >
        learivo
      </span>
    </span>
  );
}
