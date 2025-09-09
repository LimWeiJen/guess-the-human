# 🎮 Guess The Human

## 🧍 Models
- [x] Custom/free assets
- [ ] 12 characters with animations (historical figures)
	- [x] Cleopatra
	- [x] Einstein
	- [x] Marcus Aurelius
	- [x] George S Patton
	- [x] Nikola Tesla
	- [x] Mother Teresa
	- [x] Miyamoto Musashi
	- [x] Emperor Qin
	- [ ] Wu Ze Tian
	- [x] Ibn Khaldun
	- [x] Nabi Muhammad
	- [ ] Characters are subject to change based on model availability, but it is guaranteed to be 12 characters based on historical figures.
- [x] Environment assets

## 🎮 Gameplay Logic

### 🧠 Plot Generation
- [x] AI-generated plot/theme
  - [x] Game master announces scenario at the beginning

### 🗣️ Turn-Based Dialogue
- [x] System for turn-taking
  - [x] Highlight player whose turn it is
  - [x] Countdown timer for speaking turn
- [x] Player input
  - [x] STT (Speech-to-Text) integration
- [x] AI response system
  - [x] Interpret questions
  - [x] Respond based on initial personality trait
  - [x] Output using TTS (Text-to-Speech)
- [x] AI personalities
  - [x] At least 3-5 distinct personalities (e.g. sarcastic, paranoid, logical, cheerful)
  - [x] AI picks one at the start of game

### 🗳️ Voting Phase
- [x] After each round, all players vote on who they suspect is human
  - [x] Click-to-vote interface
- [x] AI logic to detect human

### 🏆 Endgame Conditions
- [x] After X rounds
  - [x] Game declares win for AI or humans (Humans win if only one AI is left)

## 🧑 Human Character Controls
- [x] Look around using mouse
- [x] Press Space to open mic during turn
- [x] Vote by clicking on a character