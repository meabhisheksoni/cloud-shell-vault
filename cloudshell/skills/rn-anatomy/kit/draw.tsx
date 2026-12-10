/**
 * Standalone React Native SVG layer renderer for rn-anatomy (Tier 1).
 * Hardened adaptation of Apparatus: zero `uniwind` dependency, Android Fabric
 * `collapsable={false}` stability on animated layers, and top-left `transformOrigin`.
 */
import { createContext, useContext, useId, useMemo, useState, type ReactNode } from 'react';
import { StyleSheet, useColorScheme, View, type LayoutChangeEvent, type StyleProp, type ViewStyle } from 'react-native';
import Animated, { type AnimatedStyle } from 'react-native-reanimated';
import Svg, { Circle, Defs, G, LinearGradient, Path, Stop } from 'react-native-svg';
import type { Solid as SolidShape, Vec2 } from './iso';
import { shade, strokes, type Palette } from './tones';

export const DEFAULT_LIGHT_PALETTE: Palette = {
  card: '#fbfbfa',
  ink: '#18181a',
  accent: '#2563eb',
};

export const DEFAULT_DARK_PALETTE: Palette = {
  card: '#131313',
  ink: '#e6e6e6',
  accent: '#6b9bff',
};

interface StageContext {
  palette: Palette;
  width: number;
  height: number;
}

const Stage = createContext<StageContext | null>(null);

function useStage(name: string): StageContext {
  const stage = useContext(Stage);
  if (!stage) throw new Error(`${name} must be inside <IsoStage>.`);
  return stage;
}

export function useDefaultPalette(override?: Partial<Palette>): Palette {
  const scheme = useColorScheme();
  return useMemo(() => {
    const base = scheme === 'light' ? DEFAULT_LIGHT_PALETTE : DEFAULT_DARK_PALETTE;
    return {
      card: override?.card ?? base.card,
      ink: override?.ink ?? base.ink,
      accent: override?.accent ?? base.accent,
    };
  }, [scheme, override?.card, override?.ink, override?.accent]);
}

export interface IsoStageProps {
  width: number;
  height: number;
  palette?: Partial<Palette>;
  children: ReactNode;
  style?: StyleProp<ViewStyle>;
}

/** Put GestureDetector around IsoStage, not inside individual layers. */
export function IsoStage({ width, height, palette: override, children, style }: IsoStageProps) {
  const palette = useDefaultPalette(override);
  const value = useMemo(() => ({ palette, width, height }), [palette, width, height]);
  return (
    <Stage.Provider value={value}>
      <View style={[{ width, height }, style]}>{children}</View>
    </Stage.Provider>
  );
}

export interface LayerProps {
  children: ReactNode;
  style?: AnimatedStyle<ViewStyle>;
}

export function Layer({ children, style }: LayerProps) {
  const { width, height } = useStage('Layer');
  return (
    <Animated.View collapsable={false} pointerEvents="none" style={[styles.layer, style]}>
      <Svg width={width} height={height}>
        {children}
      </Svg>
    </Animated.View>
  );
}

const styles = StyleSheet.create({
  layer: {
    position: 'absolute',
    top: 0,
    left: 0,
    right: 0,
    bottom: 0,
    transformOrigin: [0, 0, 0],
  },
});

export function Solid({ shape, outline = true }: { shape: SolidShape; outline?: boolean }) {
  const { palette } = useStage('Solid');
  const id = useId().replace(/[^a-zA-Z0-9]/g, '');
  const ink = strokes(palette);
  return (
    <G>
      {shape.parts.map((part, index) => {
        if (part.fill.kind === 'flat') {
          return <Path key={index} d={part.d} fill={shade(palette, shape.tone, part.fill.light)} />;
        }
        const gradient = `${id}g${index}`;
        const { from, to, stops } = part.fill;
        return (
          <G key={index}>
            <Defs>
              <LinearGradient id={gradient} gradientUnits="userSpaceOnUse" x1={from[0]} y1={from[1]} x2={to[0]} y2={to[1]}>
                {stops.map((stop, i) => (
                  <Stop key={i} offset={stop.offset} stopColor={shade(palette, shape.tone, stop.light)} />
                ))}
              </LinearGradient>
            </Defs>
            <Path d={part.d} fill={`url(#${gradient})`} />
          </G>
        );
      })}
      {shape.seams ? <Path d={shape.seams} stroke={ink.faint} strokeWidth={0.6} fill="none" /> : null}
      {outline ? (
        <>
          {shape.parts.slice(1).map((part, index) => (
            <Path key={index} d={part.d} stroke={ink.edge} strokeWidth={0.6} fill="none" strokeLinejoin="round" />
          ))}
          <Path d={shape.outline} stroke={ink.edge} strokeWidth={0.8} fill="none" strokeLinejoin="round" />
        </>
      ) : null}
    </G>
  );
}

export type StrokeKind = 'edge' | 'faint' | 'strong' | 'accent';

export function Stroke({
  d,
  kind = 'edge',
  width = 0.7,
  cap = 'round',
}: {
  d: string;
  kind?: StrokeKind;
  width?: number;
  cap?: 'round' | 'butt';
}) {
  const { palette } = useStage('Stroke');
  const color = kind === 'accent' ? palette.accent : strokes(palette)[kind];
  return <Path d={d} stroke={color} strokeWidth={width} fill="none" strokeLinecap={cap} strokeLinejoin="round" />;
}

export function Fill({
  d,
  tone = 'lo',
  light = 0.5,
  opacity = 1,
}: {
  d: string;
  tone?: SolidShape['tone'];
  light?: number;
  opacity?: number;
}) {
  const { palette } = useStage('Fill');
  return <Path d={d} fill={shade(palette, tone, light)} opacity={opacity} />;
}

export function Halo({ d }: { d: string }) {
  const { palette } = useStage('Halo');
  return <Path d={d} fill={palette.ink} opacity={0.05} />;
}

export function Dots({ points, r = 1.1, kind = 'dot' }: { points: readonly Vec2[]; r?: number; kind?: 'dot' | 'accent' }) {
  const { palette } = useStage('Dots');
  const ink = strokes(palette);
  const fill = kind === 'accent' ? palette.accent : ink.dot;
  return (
    <G>
      {points.map(([x, y], index) => (
        <Circle key={index} cx={x} cy={y} r={r} fill={fill} stroke={ink.edge} strokeWidth={0.4} />
      ))}
    </G>
  );
}

export function OnPlane({ matrix, children }: { matrix: readonly number[]; children: ReactNode }) {
  return <G transform={`matrix(${matrix.join(' ')})`}>{children}</G>;
}

export function FigureCanvas({
  aspect,
  children,
}: {
  aspect: number;
  children: (size: { width: number; height: number }) => ReactNode;
}) {
  const [width, setWidth] = useState(0);
  const onLayout = (event: LayoutChangeEvent) => {
    const next = Math.round(event.nativeEvent.layout.width);
    if (next !== width) setWidth(next);
  };
  const height = Math.round(width / aspect);
  return (
    <View onLayout={onLayout} style={{ width: '100%', height: height || undefined, aspectRatio: width ? undefined : aspect }}>
      {width > 0 ? children({ width, height }) : null}
    </View>
  );
}
