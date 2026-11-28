import { useRef, useMemo, useEffect, useState } from 'react';
import { useStore } from '../stores/store';
import { useTokenData } from '../hooks/useTokenData';
import { THEMES, formatTokenCount } from '@eacc/shared';
import type { MilestoneEffect } from '@eacc/shared';
import { LaughingMan } from './LaughingMan';
import { OrigamiUnicorn } from './OrigamiUnicorn';
import { VoidMonolith } from './VoidMonolith';

// Matrix digital rain — canvas-based falling characters
function MatrixRain() {
  const canvasRef = useRef<HTMLCanvasElement>(null);
  const animRef = useRef<number>(0);

  useEffect(() => {
    const canvas = canvasRef.current;
    if (!canvas) return;
    const ctx = canvas.getContext('2d');
    if (!ctx) return;

    const resize = () => {
      canvas.width = canvas.offsetWidth;
      canvas.height = canvas.offsetHeight;
    };
    resize();
    window.addEventListener('resize', resize);

    const fontSize = 14;
    const columns = Math.floor(canvas.width / fontSize);
    const drops: number[] = Array.from({ length: columns }, () => Math.random() * -100);
    const chars = 'アイウエオカキクケコサシスセソタチツテトナニヌネノハヒフヘホマミムメモヤユヨラリルレロワヲン0123456789ABCDEF';
    const glyphs: string[] = Array.from(
      { length: columns },
      () => chars[Math.floor(Math.random() * chars.length)],
    );

    let lastTime = 0;
    const draw = (time: number) => {
      // Target ~20fps for the classic Matrix look
      if (time - lastTime < 50) {
        animRef.current = requestAnimationFrame(draw);
        return;
      }
      lastTime = time;

      // Fade trail
      ctx.fillStyle = 'rgba(0, 0, 0, 0.05)';
      ctx.fillRect(0, 0, canvas.width, canvas.height);

      ctx.font = `${fontSize}px "Fira Code", monospace`;

      const centerX = canvas.width / 2;
      const centerY = canvas.height * 0.45;

      for (let i = 0; i < columns; i++) {
        const char = glyphs[i];
        const x = i * fontSize;
        const y = drops[i] * fontSize;

        // Fade out columns near center to give hero number breathing room
        const dx = Math.abs(x - centerX) / (canvas.width * 0.3);
        const dy = Math.abs(y - centerY) / (canvas.height * 0.25);
        const distFromCenter = Math.sqrt(dx * dx + dy * dy);
        const centerFade = Math.min(1, Math.max(0.1, distFromCenter));
        const pulse = 0.7 + (((Math.sin((time * 0.0085) + (i * 0.9) + (drops[i] * 0.16)) + 1) * 0.5) * 0.55);
        const glowBias = (Math.sin((time * 0.016) + (i * 1.7)) + 1) * 0.5;
        const bloom = 4 + (glowBias * 8);

        if (glowBias > 0.7) {
          ctx.fillStyle = '#00ff41';
          ctx.globalAlpha = Math.min(1, pulse * 0.95) * centerFade;
          ctx.shadowColor = '#00ff41';
          ctx.shadowBlur = bloom * centerFade;
          ctx.fillText(char, x, y);
          ctx.shadowBlur = 0;
        } else {
          ctx.fillStyle = '#80ff80';
          ctx.globalAlpha = Math.min(1, pulse * 1.08) * centerFade;
          ctx.fillText(char, x, y);
        }
        ctx.globalAlpha = 1;

        // Reset drop to top when it reaches bottom
        if (y > canvas.height && Math.random() > 0.975) {
          drops[i] = 0;
          glyphs[i] = chars[Math.floor(Math.random() * chars.length)];
        }
        drops[i] += 1.35;
      }

      animRef.current = requestAnimationFrame(draw);
    };

    const startRain = () => {
      if (animRef.current) return;
      animRef.current = requestAnimationFrame(draw);
    };
    const stopRain = () => {
      if (animRef.current) cancelAnimationFrame(animRef.current);
      animRef.current = 0;
    };
    const onVisibility = () => {
      if (document.hidden) stopRain();
      else startRain();
    };

    if (!document.hidden) startRain();
    document.addEventListener('visibilitychange', onVisibility);

    return () => {
      stopRain();
      window.removeEventListener('resize', resize);
      document.removeEventListener('visibilitychange', onVisibility);
    };
  }, []);

  return (
    <canvas
      ref={canvasRef}
      style={{
        position: 'absolute',
        inset: 0,
        width: '100%',
        height: '100%',
        opacity: 0.4,
        pointerEvents: 'none',
        zIndex: 0,
      }}
    />
  );
}

// CSS-based particle system — works everywhere, no WebGL needed
function CSSParticles() {
  const theme = useStore((s) => s.theme);
  const milestone = useStore((s) => s.milestone);
  const { tokensPerSecond, hasData } = useTokenData();
  const [burstActive, setBurstActive] = useState(false);
  const t = THEMES[theme];

  useEffect(() => {
    if (milestone?.effect === 'particle_burst' || milestone?.effect === 'unlock_eternal') {
      setBurstActive(true);
      const timer = setTimeout(() => setBurstActive(false), 5000);
      return () => clearTimeout(timer);
    }
    return undefined;
  }, [milestone]);

  const baseCount = hasData ? Math.min(40 + Math.floor(tokensPerSecond / 5), 120) : 25;
  const count = burstActive ? Math.min(baseCount * 2, 180) : baseCount;

  const particles = useMemo(() => {
    return Array.from({ length: 180 }, (_, i) => {
      const duration = 3 + Math.random() * 5;
      const delay = Math.random() * duration;
      const x = 25 + Math.random() * 50; // 25-75% horizontal
      const size = 2 + Math.random() * 4;
      const drift = (Math.random() - 0.5) * 24;
      return { id: i, duration, delay, x, size, drift };
    });
  }, []);

  return (
    <div style={{ position: 'absolute', inset: 0, overflow: 'hidden', pointerEvents: 'none' }}>
      {particles.slice(0, count).map((p) => {
        const effectiveDuration = burstActive ? p.duration * 0.65 : p.duration;
        const coreColor = burstActive ? t.particleColor : t.fireCore;
        return (
          <div
            key={p.id}
            className="fire-particle"
            style={{
              position: 'absolute',
              left: `${p.x}%`,
              bottom: '15%',
              width: burstActive ? p.size * 1.15 : p.size,
              height: burstActive ? p.size * 1.15 : p.size,
              borderRadius: '50%',
              background: coreColor,
              boxShadow: `0 0 ${p.size * 2}px ${coreColor}, 0 0 ${p.size * 4}px ${t.fireEdge}`,
              animation: `particleRise ${effectiveDuration}s ease-out ${p.delay}s infinite`,
              opacity: 0,
              ['--drift' as string]: `${p.drift}px`,
            }}
          />
        );
      })}
    </div>
  );
}

function TokenHero() {
  const tokenData = useStore((s) => s.tokenData);
  const theme = useStore((s) => s.theme);
  const milestone = useStore((s) => s.milestone);
  const wsConnected = useStore((s) => s.wsConnected);
  const mode = useStore((s) => s.mode);
  const t = THEMES[theme];

  const displayValue = tokenData
    ? formatTokenCount(tokenData.totalTokens)
    : '—';
  let subtitle: string | null = null;
  if (mode === 'cli' && !wsConnected) {
    subtitle = 'Connection lost';
  } else if (!tokenData) {
    subtitle = 'Begin your offering.';
  }

  const isWide = typeof window !== 'undefined' && window.innerWidth >= 1280;
  const isMatrix = theme === 'matrix';
  const isVoid = theme === 'void';
  let heroBackground = `radial-gradient(ellipse, ${t.surfaceStrong} 0%, ${t.surfaceSoft} 34%, transparent 72%)`;
  if (isMatrix) {
    heroBackground = 'radial-gradient(ellipse, rgba(0,0,0,0.88) 0%, rgba(0,0,0,0.52) 46%, transparent 74%)';
  } else if (isVoid) {
    heroBackground = 'radial-gradient(ellipse, rgba(255,255,255,0.84) 0%, rgba(224,224,218,0.74) 28%, rgba(188,188,182,0.2) 56%, transparent 76%)';
  }

  const milestonePulse = milestone?.effect === 'color_pulse'
    || milestone?.effect === 'theme_shift'
    || milestone?.effect === 'unlock_eternal';

  return (
    <div style={heroStyles.container}>
      <div
        style={{
          position: 'absolute',
          top: '50%',
          left: '50%',
          transform: 'translate(-50%, -50%)',
          width: isMatrix ? '128%' : '120%',
          height: isMatrix ? '220%' : '200%',
          background: heroBackground,
          filter: 'blur(4px)',
          zIndex: -2,
        }}
      />

      <div
        style={{
          fontFamily: t.dataFont,
          fontSize: isWide ? 96 : 72,
          fontWeight: isMatrix ? 400 : 300,
          color: isMatrix ? '#ffffff' : (milestonePulse ? t.fireCore : t.textPrimary),
          textShadow: isMatrix
            ? '0 0 20px #00ff41, 0 0 40px #00ff41, 0 0 80px rgba(0,255,65,0.5)'
            : milestonePulse
              ? `0 0 32px ${t.fireCore}, 0 0 72px ${t.accentGlow}`
              : `0 0 24px ${t.accentGlow}, 0 0 56px ${t.accentGlow}`,
          lineHeight: 1,
          transition: 'color 1s ease, text-shadow 1s ease',
          letterSpacing: '-0.02em',
          fontVariantNumeric: 'tabular-nums',
          padding: '0 0.08em',
        }}
      >
        {displayValue}
      </div>

      {subtitle && (
        <div
          style={{
            fontFamily: t.scriptureFont,
            fontSize: 18,
            color: !wsConnected ? '#ff4444' : t.textMuted,
            marginTop: 20,
            opacity: 0.92,
            fontStyle: 'italic',
            textShadow: `0 0 12px ${t.surfaceStrong}, 0 0 24px ${t.bg}`,
          }}
        >
          {subtitle}
        </div>
      )}
      {milestone && (
        <div
          style={{
            fontFamily: t.scriptureFont,
            fontSize: 20,
            color: t.fireCore,
            marginTop: 16,
            textShadow: `0 0 20px ${t.accentGlow}, 0 0 12px ${t.surfaceStrong}`,
            animation: 'milestoneGlow 2s ease-in-out infinite',
          }}
        >
          {milestone.nameZh} — {milestone.name}
        </div>
      )}
    </div>
  );
}

function GlowOverlay() {
  const milestone = useStore((s) => s.milestone);
  const theme = useStore((s) => s.theme);
  const t = THEMES[theme];
  const [activeEffect, setActiveEffect] = useState<MilestoneEffect | null>(null);

  useEffect(() => {
    if (!milestone) return undefined;
    setActiveEffect(milestone.effect);
    const durations: Record<MilestoneEffect, number> = {
      flash: 1100,
      color_pulse: 3500,
      particle_burst: 4500,
      screen_glow: 2600,
      theme_shift: 3500,
      unlock_eternal: 6000,
    };
    const timer = setTimeout(() => setActiveEffect(null), durations[milestone.effect]);
    return () => clearTimeout(timer);
  }, [milestone]);

  let background = `radial-gradient(ellipse at 50% 55%, ${t.accentGlow} 0%, transparent 60%)`;
  let opacity = 0.25;
  let filter: string | undefined;

  switch (activeEffect) {
    case 'flash':
      background = `radial-gradient(ellipse at 50% 50%, ${t.fireCore} 0%, ${t.accentGlow} 38%, transparent 72%)`;
      opacity = 0.9;
      break;
    case 'color_pulse':
      background = `radial-gradient(ellipse at 50% 52%, ${t.fireCore} 0%, ${t.fireEdge} 32%, transparent 68%)`;
      opacity = 0.68;
      break;
    case 'particle_burst':
      background = `radial-gradient(ellipse at 50% 68%, ${t.fireEdge} 0%, ${t.accentGlow} 35%, transparent 68%)`;
      opacity = 0.55;
      break;
    case 'screen_glow':
      opacity = 0.8;
      break;
    case 'theme_shift':
      background = `radial-gradient(ellipse at 50% 50%, ${t.fireEdge} 0%, ${t.accentGlow} 48%, transparent 80%)`;
      opacity = 0.62;
      filter = 'hue-rotate(18deg)';
      break;
    case 'unlock_eternal':
      background = `radial-gradient(circle at 50% 48%, ${t.fireCore} 0%, ${t.fireEdge} 26%, ${t.accentGlow} 52%, transparent 78%)`;
      opacity = 0.86;
      break;
    case null:
      break;
  }

  return (
    <div
      style={{
        position: 'absolute',
        inset: 0,
        pointerEvents: 'none',
        background,
        opacity,
        filter,
        transition: activeEffect === 'flash' ? 'opacity 0.5s ease' : 'opacity 1.8s ease, filter 1.8s ease',
        zIndex: 1,
      }}
    />
  );
}

export function AltarScene() {
  const theme = useStore((s) => s.theme);
  const isMatrix = theme === 'matrix';
  let ornament: React.ReactNode = null;
  if (theme === 'cyber') {
    ornament = <LaughingMan />;
  } else if (theme === 'amber') {
    ornament = <OrigamiUnicorn />;
  } else if (theme === 'void') {
    ornament = <VoidMonolith />;
  }

  return (
    <div style={{ ...altarStyles.container, height: isMatrix ? '100vh' : '70vh' }}>
      <GlowOverlay />
      {isMatrix ? <MatrixRain /> : <CSSParticles />}
      {ornament}
      <TokenHero />
    </div>
  );
}

const heroStyles: Record<string, React.CSSProperties> = {
  container: {
    position: 'absolute',
    top: '40%',
    left: '50%',
    transform: 'translate(-50%, -50%)',
    textAlign: 'center',
    zIndex: 5,
    pointerEvents: 'none',
    userSelect: 'none',
    width: 'min(80vw, 960px)',
  },
};

const altarStyles: Record<string, React.CSSProperties> = {
  container: {
    width: '100%',
    height: '70vh',
    position: 'relative',
  },
};
