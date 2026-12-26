# Chips, store and earning money

This note describes the chips and diamonds in the game and what is needed to sell them for real money.
The whole system is switched off in the published game (`Economy.enabled`, built with
`--dart-define=PASTRA_ECONOMY=true`).

## How other games do it

The popular card and tile game apps use the same model:

- **Chips** are the main currency. Players get them from a daily bonus, free chips, inviting friends and
  watching ads, and can buy packs (from $0.49 to $99.99 in one of the big apps).
- **Salons / stakes:** a player enters a salon of their level or sets their own stake.
- Extra sales such as **VIP, tickets and a wheel**, **tournaments** (entry fee and prize) and themes for
  each season.
- **Reward centre:** chips for watching ads.
- The important rule: chips can **never be turned into money**. Under the Google Play rules, playing for
  a prize of real value with money or bought game currency is gambling and needs a licence. So there is
  no cashing out and no sending of chips between players (it would create a black market).

## The system in Pastra

| What | Value |
| --- | --- |
| Start | 2,500 chips, 10 diamonds |
| Salons | Friendly 0 · Rookie 100 · Amateur 500 (level 3) · Professional 2,500 (level 6) · Master 10,000 (level 10) · VIP 50,000 (level 15) |
| Table | Everybody pays the entry when the game starts; each winner gets 2 × entry minus a 10 % table fee (Rookie: pay 100, get 180). At tables with a stake the computer always plays on "hard". |
| Daily bonus | 500 · 750 · 1,000 · 1,500 · 2,000 · 3,000 · 5,000 (+5 diamonds). After a missed day it starts again at day 1. |
| Free chips | 300 every 3 hours (1,000 for a player with fewer than 100) |
| New level | 250 × the new level in chips + 3 diamonds |
| Win against the computer | beginner 10 · easy 20 · medium 40 · hard 80 · expert 120 · master 160 chips |
| Tournaments | Entry: quick cup 200, classic and team cup 500. One win = the entry back, final = 2×, champion = 4× |
| Store | 21 tables and 21 card backs. Common (20–45 thousand chips) · rare (50–90 thousand chips or 60–100 diamonds) · epic (110–220 diamonds or 250 thousand chips) · legendary (350–400 diamonds). The Olympus table and card back come only in the Legend pack, the VIP gold table and VIP crown card back only with VIP. |
| Diamonds → chips | 10 → 5,000 · 50 → 30,000 · 200 → 150,000 |
| Packs for real money (suggested prices) | Chips: 4K $0.49 · 10K $0.99 · 60K $4.99 · 150K $9.99 · 400K $19.99 · 1.2M $49.99 · 3M $99.99. Diamonds: 50 $0.99 · 300 $4.99 · 700 $9.99 · 1,600 $19.99 · 4,500 $49.99 |
| VIP (needs a server) | 7 days $2.99 (+20 diamonds) · 30 days $9.99 (+100 diamonds, best value) · 90 days $24.99 (+350 diamonds). Gives: daily bonus ×2, free chips ×2 and every 2 hours, +20 % chips for a win, VIP table and card back, golden VIP badge |
| Offers (need a server) | Starter $1.99 (25K chips, 50 diamonds, Jade table; once per player) · Collector $9.99 (4 rare card backs, 100 diamonds) · Royal $14.99 (150K chips, 300 diamonds, Gilded onyx table, Phoenix card back) · Legend $39.99 (500K chips, 1,000 diamonds, Olympus table and card back, 30 days of VIP) |

All numbers are in `lib/game/economy.dart`; that is the only place to change them.

The table fee and the tournament entries take chips out of the game. This keeps the chips worth something
and brings players back to the bonus and the store.

## Limits today

1. **The balance is kept on the device** (shared_preferences), so somebody who knows how can change it.
   Before anything is sold for real money, the balance has to move to a server: Firebase **Blaze** plan
   with **Cloud Functions** (check purchases, share out the pot, give the daily bonus). The database rules
   must not let the client write the balance.
2. **The buy buttons say "coming soon".** There is no payment in the web version yet.

## Steps to sell for real money in the phone apps

1. A **Google Play Console** account ($25 once) and/or the **Apple Developer Program** ($99 a year). Both
   ask for a payment profile with tax and bank details. The stores keep 15 % (first $1 million) or 30 % of
   the sales.
2. Create the products in the stores (consumable products) with the ids of `Economy.chipPacks` and
   `Economy.diamondPacks`.
3. Add the `in_app_purchase` package and replace the "coming soon" message with the real purchase (show
   the local price that comes from the store).
4. Check the receipt with a **Cloud Function** and add the chips on the server.
5. Optional: ads. In the phone apps **AdMob** (a rewarded video for chips, ads between games). On the web
   Google's **AdSense** with H5 Games Ads, which has to be applied for.
6. Store declarations: answer the "simulated gambling" question of the age rating truthfully (card games
   with chip stakes usually get 12+ or 17+) and link the privacy page.

> This is not legal or tax advice. Talk to an accountant about tax and consumer rules in your country
> before selling anything.
