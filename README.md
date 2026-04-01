# SplitSense

**AI-Powered Group Bill Splitting Made Simple**

SplitSense is a Flutter mobile application that revolutionizes group bill splitting by combining OCR bill parsing, natural language split instructions, AI-driven conflict resolution, and graph-based debt minimization — all integrated with UPI for seamless one-tap settlements.

Built for **Fin-O-Hack 2026** by Team Lib Gang Lite (Sakshi Shahani, Soumya Gupta) for the **AI for Paytm Users** track.

## ✨ Features

- **📸 Snap & Scan**: OCR-powered bill scanning with automatic item recognition
- **🗣️ Natural Language Splits**: Voice and text instructions like "Sakshi pays for drinks, split food equally"
- **🤖 AI Conflict Resolution**: Claude-powered chat system to resolve disputes
- **📊 Smart Settlements**: Graph-based algorithm minimizes transaction count
- **💳 UPI Integration**: One-tap payments through Paytm deep links
- **🏆 Trust Scores**: Gamified reputation system with badges
- **👥 Auto Group Creation**: Instant groups from bill scans

## 🚀 Getting Started

### Prerequisites

- Flutter 3.x or higher
- Dart SDK
- Android Studio / Xcode for platform-specific builds
- Anthropic Claude API key (for AI features)

### Installation

1. **Clone the repository**
   ```bash
   git clone https://github.com/your-username/splitsense.git
   cd splitsense
   ```

2. **Install dependencies**
   ```bash
   flutter pub get
   ```

3. **Set up environment variables**
   ```bash
   cp .env.example .env
   # Add your Claude API key to .env
   ```

4. **Run the app**
   ```bash
   flutter run
   ```

### Platform Setup

**iOS:**
```bash
cd ios
pod install
cd ..
flutter run
```

**Android:**
```bash
flutter run
```

## 📱 Usage

1. **Snap a Bill**: Use the camera to scan receipts
2. **Describe Splits**: Say how to split items naturally
3. **Resolve Conflicts**: Chat with AI to settle disputes
4. **Settle Up**: Minimize transactions with smart graph solver
5. **Pay Instantly**: UPI integration for quick settlements

## 🏗️ Architecture

SplitSense follows a clean architecture with:

- **Presentation Layer**: Flutter widgets with Material 3 design
- **State Management**: Riverpod for reactive state handling
- **Services**: Claude AI integration and local graph solver
- **Models**: Strongly typed data classes for bills, splits, and transactions

## 🤝 Contributing

This is a hackathon project. For contributions:

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Submit a pull request

## 📄 License

This project is licensed under the MIT License - see the LICENSE file for details.

## 🙏 Acknowledgments

- Built with ❤️ for Fin-O-Hack 2026
- Powered by Anthropic Claude
- Flutter framework
- Paytm UPI ecosystem
