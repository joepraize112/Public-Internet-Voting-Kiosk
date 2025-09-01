# 🗳️ Electnode - Public Internet Voting Kiosk

> Secure vote tokens for public events on the Stacks blockchain

## 📋 Overview

Electnode is a decentralized voting system that enables secure, transparent voting for public events. Users purchase vote tokens with STX and can participate in various voting events created by the community.

## ✨ Features

- 🎫 **Token-based Voting**: Purchase vote tokens with STX to participate
- 🏛️ **Event Creation**: Anyone can create voting events with custom options
- ⏰ **Time-bound Voting**: Events have configurable start and end blocks
- 🔒 **One Vote Per Person**: Prevents double voting per event
- 📊 **Real-time Results**: View voting results and statistics
- 👑 **Event Management**: Creators can extend or end their events

## 🚀 Quick Start

### Prerequisites
- Clarinet installed
- Stacks wallet with STX tokens

### Installation

1. Clone the repository
2. Navigate to the project directory
3. Deploy the contract using Clarinet

```bash
clarinet deploy
```

## 📖 Usage Guide

### 💰 Purchase Vote Tokens

Before voting, you need to purchase vote tokens:

```clarity
(contract-call? .Electnode purchase-vote-tokens u10)
```

### 🎯 Create a Voting Event

Create a new voting event with title, description, duration, and options:

```clarity
(contract-call? .Electnode create-event 
  "Best Pizza Topping" 
  "Vote for your favorite pizza topping!"
  u1000  ;; Duration in blocks
  (list "Pepperoni" "Mushrooms" "Pineapple" "Cheese")
)
```

### 🗳️ Cast Your Vote

Vote on an active event by specifying the event ID and option index:

```clarity
(contract-call? .Electnode cast-vote u1 u0)  ;; Vote for option 0 in event 1
```

### 📊 View Results

Check the results of any event:

```clarity
(contract-call? .Electnode get-event-results u1)
```

## 🔧 Contract Functions

### Public Functions

| Function | Description |
|----------|-------------|
| `purchase-vote-tokens` | Buy vote tokens with STX |
| `create-event` | Create a new voting event |
| `cast-vote` | Submit a vote for an event |
| `end-event` | End an active event (creator/owner only) |
| `extend-event` | Extend event duration (creator only) |
| `set-token-price` | Update token price (owner only) |

### Read-Only Functions

| Function | Description |
|----------|-------------|
| `get-event` | Get event details |
| `get-vote` | Get a specific vote |
| `get-vote-count` | Get vote count for an option |
| `get-voter-tokens` | Get user's token balance |
| `get-event-results` | Get complete event results |
| `has-voted` | Check if user voted in event |
| `is-event-active` | Check if event is currently active |

## 💡 Example Workflow

1. **🎫 Buy Tokens**: Purchase vote tokens for 1 STX each
2. **📝 Create Event**: Set up a voting event with your options
3. **📢 Share**: Share the event ID with participants
4. **🗳️ Vote**: Participants cast their votes using tokens
5. **📊 Results**: View real-time results and final outcomes

## 🛡️ Security Features

- ✅ Prevents double voting per event
- ✅ Time-bound voting periods
- ✅ Token-based participation (prevents spam)
- ✅ Creator and owner permissions
- ✅ Immutable vote records

## 🏗️ Technical Details

- **Language**: Clarity
- **Blockchain**: Stacks
- **Token Standard**: Custom vote tokens
- **Block-based Timing**: Uses Stacks block height for timing

## 📈 Token Economics

- Default token price: 1 STX = 1 Vote Token
- Tokens are consumed when voting
- Contract owner can adjust token pricing
- Revenue goes to contract deployer

## 🤝 Contributing

Feel free to submit issues and enhancement requests!

## 📄 License

This project is open source and available under the MIT License.


