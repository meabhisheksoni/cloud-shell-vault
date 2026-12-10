/**
 * Standalone zero-dependency Apparatus card frame for rn-anatomy.
 * Fixed single-line readout + hint prevents card height jitter under touch.
 */
import type { ReactNode } from 'react';
import { StyleSheet, Text, useColorScheme, View, type StyleProp, type ViewStyle } from 'react-native';

export interface ApparatusFrameProps {
  figure: number;
  title: string;
  hint: string;
  readout: string;
  caption?: ReactNode;
  children: ReactNode;
  style?: StyleProp<ViewStyle>;
}

export function ApparatusFrame({
  figure,
  title,
  hint,
  readout,
  caption,
  children,
  style,
}: ApparatusFrameProps) {
  const dark = useColorScheme() !== 'light';
  const colors = dark
    ? { bg: '#131313', border: '#2a2a2a', ink: '#e6e6e6', muted: '#8c8c90' }
    : { bg: '#fbfbfa', border: '#d4d4d6', ink: '#18181a', muted: '#57575a' };

  return (
    <View style={style}>
      <View style={[styles.card, { backgroundColor: colors.bg, borderColor: colors.border }]}>
        <View style={[styles.row, styles.header, { borderBottomColor: colors.border }]}>
          <Text style={[styles.title, { color: colors.ink }]} numberOfLines={1}>
            {title}
          </Text>
          <Text style={[styles.fig, { color: colors.muted }]}>{`Fig. ${figure}`}</Text>
        </View>
        <View style={styles.panel}>{children}</View>
        <View style={[styles.footer, { borderTopColor: colors.border }]}>
          <Text style={[styles.readout, { color: colors.ink }]} numberOfLines={1}>
            {readout}
          </Text>
          <Text style={[styles.hint, { color: colors.muted }]} numberOfLines={1}>
            {hint}
          </Text>
        </View>
      </View>
      {caption ? (
        typeof caption === 'string' ? (
          <Text style={[styles.caption, { color: colors.muted }]}>{caption}</Text>
        ) : (
          <View style={styles.captionWrap}>{caption}</View>
        )
      ) : null}
    </View>
  );
}

const styles = StyleSheet.create({
  card: {
    borderWidth: StyleSheet.hairlineWidth,
    borderRadius: 16,
    overflow: 'hidden',
  },
  row: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
  },
  header: {
    paddingHorizontal: 14,
    paddingVertical: 10,
    borderBottomWidth: StyleSheet.hairlineWidth,
  },
  title: {
    fontSize: 13,
    fontWeight: '600',
    flex: 1,
    marginRight: 8,
  },
  fig: {
    fontSize: 12,
    fontVariant: ['tabular-nums'],
  },
  panel: {
    padding: 8,
  },
  footer: {
    paddingHorizontal: 14,
    paddingVertical: 10,
    borderTopWidth: StyleSheet.hairlineWidth,
    gap: 2,
  },
  readout: {
    fontSize: 13,
    fontWeight: '500',
    fontVariant: ['tabular-nums'],
  },
  hint: {
    fontSize: 12,
  },
  caption: {
    fontSize: 12,
    marginTop: 8,
    paddingHorizontal: 4,
  },
  captionWrap: {
    marginTop: 8,
    paddingHorizontal: 4,
  },
});
