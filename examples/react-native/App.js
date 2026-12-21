// SPDX-FileCopyrightText: 2026 The TalkOver contributors
// SPDX-License-Identifier: Apache-2.0
// Three small screens to walk with VoiceOver. The launch argument -screen picks one of them:
//   xcrun simctl launch booted com.example.basket -screen basket|problems|orders
import Ionicons from '@expo/vector-icons/Ionicons';
import { Image, Pressable, ScrollView, Settings, StyleSheet, Switch, Text, TextInput, View } from 'react-native';

function Basket() {
  return (
    <View style={styles.screen}>
      <Text accessibilityRole="header" style={styles.title}>Basket</Text>
      {['Milk', 'Bread'].map((name) => (
        <View key={name} style={styles.row}>
          <Text style={styles.text}>{name}</Text>
          <Pressable accessibilityRole="button" accessibilityLabel={`Remove ${name.toLowerCase()}`} style={styles.button}>
            <Text style={styles.text}>Remove</Text>
          </Pressable>
        </View>
      ))}
      <TextInput accessibilityLabel="Voucher code" placeholder="Voucher code" style={styles.input} />
      <View style={styles.row}>
        <Text style={styles.text}>Gift wrap</Text>
        <Switch accessibilityLabel="Gift wrap" value={false} />
      </View>
      <Pressable accessibilityRole="button" style={styles.button}>
        <Text style={styles.text}>Pay 4.20 euros</Text>
      </Pressable>
    </View>
  );
}

// The same basket, with mistakes in it.
function Problems() {
  return (
    <View style={styles.screen}>
      <Text accessibilityRole="header" style={styles.title}>Basket</Text>
      {/* An image that VoiceOver stops at, without a label. */}
      <Image accessible source={require('./assets/icon.png')} style={styles.image} />
      {/* An icon button without a label. */}
      <Pressable accessibilityRole="button" style={styles.button}>
        <Ionicons name="trash" size={28} />
      </Pressable>
      {/* A button without a role. */}
      <Pressable style={styles.button}>
        <Text style={styles.text}>Add to basket</Text>
      </Pressable>
      {/* A code name as the label. */}
      <Pressable accessibilityRole="button" accessibilityLabel="btn_pay" style={styles.button}>
        <Text style={styles.text}>Pay 4.20 euros</Text>
      </Pressable>
      {/* A label and a hint that are long together. */}
      <Pressable
        accessibilityRole="button"
        accessibilityLabel="Delivery, tomorrow between eight and twelve"
        accessibilityHint="Opens the other times"
        style={styles.button}
      >
        <Text style={styles.text}>Delivery: tomorrow, 8 to 12</Text>
      </Pressable>
    </View>
  );
}

// Every card is a button with the same label, and so tall that VoiceOver scrolls at each one.
function Orders() {
  return (
    <ScrollView contentContainerStyle={styles.screen}>
      <Text accessibilityRole="header" style={styles.title}>Orders</Text>
      {Array.from({ length: 8 }, (_, index) => (
        <Pressable key={index} accessibilityRole="button" accessibilityLabel="View order" style={[styles.button, styles.card]}>
          <Text style={styles.text}>Order {1024 - index}</Text>
        </Pressable>
      ))}
    </ScrollView>
  );
}

const screens = { basket: Basket, problems: Problems, orders: Orders };

export default function App() {
  const Screen = screens[Settings.get('screen')] ?? Basket;
  return <Screen />;
}

const styles = StyleSheet.create({
  screen: { paddingTop: 72, paddingHorizontal: 16, paddingBottom: 40, gap: 16 },
  title: { fontSize: 28, fontWeight: 'bold' },
  text: { fontSize: 17 },
  row: { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between' },
  button: { minHeight: 48, padding: 12, borderRadius: 8, backgroundColor: '#e3eef1', justifyContent: 'center' },
  card: { height: 400 },
  input: { minHeight: 48, padding: 12, borderRadius: 8, borderWidth: 1, borderColor: '#5a6b70', fontSize: 17 },
  image: { width: 96, height: 96 },
});
