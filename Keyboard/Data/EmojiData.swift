import Foundation

struct EmojiCategory {
    let id: String
    let title: String
    let symbol: String   // SF Symbol for the category bar
    let emoji: [String]
}

enum EmojiData {
    static let categories: [EmojiCategory] = [
        EmojiCategory(id: "smileys", title: "Smileys & People", symbol: "face.smiling", emoji: list("""
        😀 😃 😄 😁 😆 😅 🤣 😂 🙂 🙃 🫠 😉 😊 😇 🥰 😍 🤩 😘 😗 ☺️ 😚 😙 🥲 😋 😛 😜 🤪 😝 🤑 🤗 🤭 🫢 🫣 🤫 🤔 🫡 🤐 🤨 😐 😑 😶 🫥 😶‍🌫️ 😏 😒 🙄 😬 😮‍💨 🤥 🫨 😌 😔 😪 🤤 😴 😷 🤒 🤕 🤢 🤮 🤧 🥵 🥶 🥴 😵 😵‍💫 🤯 🤠 🥳 🥸 😎 🤓 🧐 😕 🫤 😟 🙁 ☹️ 😮 😯 😲 😳 🥺 🥹 😦 😧 😨 😰 😥 😢 😭 😱 😖 😣 😞 😓 😩 😫 🥱 😤 😡 😠 🤬 😈 👿 💀 ☠️ 💩 🤡 👹 👺 👻 👽 👾 🤖 😺 😸 😹 😻 😼 😽 🙀 😿 😾 🙈 🙉 🙊 💌 💘 💝 💖 💗 💓 💞 💕 💟 ❣️ 💔 ❤️‍🔥 ❤️‍🩹 ❤️ 🩷 🧡 💛 💚 💙 🩵 💜 🤎 🖤 🩶 🤍 💋 💯 💢 💥 💫 💦 💨 🕳️ 💬 👁️‍🗨️ 🗨️ 🗯️ 💭 💤 👋 🤚 🖐️ ✋ 🖖 🫱 🫲 🫳 🫴 🫷 🫸 👌 🤌 🤏 ✌️ 🤞 🫰 🤟 🤘 🤙 👈 👉 👆 🖕 👇 ☝️ 🫵 👍 👎 ✊ 👊 🤛 🤜 👏 🙌 🫶 👐 🤲 🤝 🙏 ✍️ 💅 🤳 💪 🦾 🦿 🦵 🦶 👂 🦻 👃 🧠 🫀 🫁 🦷 🦴 👀 👁️ 👅 👄 🫦 👶 🧒 👦 👧 🧑 👱 👨 🧔 👩 🧓 👴 👵 🙍 🙎 🙅 🙆 💁 🙋 🧏 🙇 🤦 🤷 🧑‍⚕️ 🧑‍🎓 🧑‍🏫 🧑‍⚖️ 🧑‍🌾 🧑‍🍳 🧑‍🔧 🧑‍🏭 🧑‍💼 🧑‍🔬 🧑‍💻 🧑‍🎤 🧑‍🎨 🧑‍✈️ 🧑‍🚀 🧑‍🚒 👮 🕵️ 💂 🥷 👷 🫅 🤴 👸 👳 👲 🧕 🤵 👰 🤰 🫃 🤱 👼 🎅 🤶 🦸 🦹 🧙 🧚 🧛 🧜 🧝 🧞 🧟 🧌 💆 💇 🚶 🧍 🧎 🏃 💃 🕺 🕴️ 👯 🧖 🧗 🤺 🏇 ⛷️ 🏂 🏌️ 🏄 🚣 🏊 ⛹️ 🏋️ 🚴 🚵 🤸 🤼 🤽 🤾 🤹 🧘 🛀 🛌 👭 👫 👬 💏 💑 👪 🗣️ 👤 👥 🫂 👣
        """)),
        EmojiCategory(id: "animals", title: "Animals & Nature", symbol: "pawprint", emoji: list("""
        🐵 🐒 🦍 🦧 🐶 🐕 🦮 🐕‍🦺 🐩 🐺 🦊 🦝 🐱 🐈 🐈‍⬛ 🦁 🐯 🐅 🐆 🐴 🫎 🫏 🐎 🦄 🦓 🦌 🦬 🐮 🐂 🐃 🐄 🐷 🐖 🐗 🐽 🐏 🐑 🐐 🐪 🐫 🦙 🦒 🐘 🦣 🦏 🦛 🐭 🐁 🐀 🐹 🐰 🐇 🐿️ 🦫 🦔 🦇 🐻 🐻‍❄️ 🐨 🐼 🦥 🦦 🦨 🦘 🦡 🐾 🦃 🐔 🐓 🐣 🐤 🐥 🐦 🐧 🕊️ 🦅 🦆 🦢 🦉 🦤 🪶 🦩 🦚 🦜 🪽 🐦‍⬛ 🪿 🐸 🐊 🐢 🦎 🐍 🐲 🐉 🦕 🦖 🐳 🐋 🐬 🦭 🐟 🐠 🐡 🦈 🐙 🐚 🪸 🪼 🐌 🦋 🐛 🐜 🐝 🪲 🐞 🦗 🪳 🕷️ 🕸️ 🦂 🦟 🪰 🪱 🦠 💐 🌸 💮 🪷 🏵️ 🌹 🥀 🌺 🌻 🌼 🌷 🪻 🌱 🪴 🌲 🌳 🌴 🌵 🌾 🌿 ☘️ 🍀 🍁 🍂 🍃 🪹 🪺 🍄 🌍 🌎 🌏 🌑 🌒 🌓 🌔 🌕 🌖 🌗 🌘 🌙 🌚 🌛 🌜 ☀️ 🌝 🌞 🪐 ⭐ 🌟 🌠 🌌 ☁️ ⛅ ⛈️ 🌤️ 🌥️ 🌦️ 🌧️ 🌨️ 🌩️ 🌪️ 🌫️ 🌬️ 🌀 🌈 🌂 ☂️ ☔ ⚡ ❄️ ☃️ ⛄ ☄️ 🔥 💧 🌊
        """)),
        EmojiCategory(id: "food", title: "Food & Drink", symbol: "fork.knife", emoji: list("""
        🍇 🍈 🍉 🍊 🍋 🍌 🍍 🥭 🍎 🍏 🍐 🍑 🍒 🍓 🫐 🥝 🍅 🫒 🥥 🥑 🍆 🥔 🥕 🌽 🌶️ 🫑 🥒 🥬 🥦 🧄 🧅 🥜 🫘 🌰 🫚 🫛 🍞 🥐 🥖 🫓 🥨 🥯 🥞 🧇 🧀 🍖 🍗 🥩 🥓 🍔 🍟 🍕 🌭 🥪 🌮 🌯 🫔 🥙 🧆 🥚 🍳 🥘 🍲 🫕 🥣 🥗 🍿 🧈 🧂 🥫 🍱 🍘 🍙 🍚 🍛 🍜 🍝 🍠 🍢 🍣 🍤 🍥 🥮 🍡 🥟 🥠 🥡 🦀 🦞 🦐 🦑 🦪 🍦 🍧 🍨 🍩 🍪 🎂 🍰 🧁 🥧 🍫 🍬 🍭 🍮 🍯 🍼 🥛 ☕ 🫖 🍵 🍶 🍾 🍷 🍸 🍹 🍺 🍻 🥂 🥃 🫗 🥤 🧋 🧃 🧉 🧊 🥢 🍽️ 🍴 🥄 🔪 🫙 🏺
        """)),
        EmojiCategory(id: "activity", title: "Activity", symbol: "soccerball", emoji: list("""
        🎃 🎄 🎆 🎇 🧨 ✨ 🎈 🎉 🎊 🎋 🎍 🎎 🎏 🎐 🎑 🧧 🎀 🎁 🎗️ 🎟️ 🎫 🎖️ 🏆 🏅 🥇 🥈 🥉 ⚽ ⚾ 🥎 🏀 🏐 🏈 🏉 🎾 🥏 🎳 🏏 🏑 🏒 🥍 🏓 🏸 🥊 🥋 🥅 ⛳ ⛸️ 🎣 🤿 🎽 🎿 🛷 🥌 🎯 🪀 🪁 🔫 🎱 🔮 🪄 🎮 🕹️ 🎰 🎲 🧩 🧸 🪅 🪩 🪆 ♠️ ♥️ ♦️ ♣️ ♟️ 🃏 🀄 🎴 🎭 🖼️ 🎨 🧵 🪡 🧶 🪢 🎤 🎧 🎼 🎹 🥁 🪘 🎷 🎺 🪗 🎸 🪕 🎻 🪈 🎬 🏹
        """)),
        EmojiCategory(id: "travel", title: "Travel & Places", symbol: "car", emoji: list("""
        🚗 🚕 🚙 🚌 🚎 🏎️ 🚓 🚑 🚒 🚐 🛻 🚚 🚛 🚜 🦯 🦽 🦼 🛴 🚲 🛵 🏍️ 🛺 🚨 🚔 🚍 🚘 🚖 🚡 🚠 🚟 🚃 🚋 🚞 🚝 🚄 🚅 🚈 🚂 🚆 🚇 🚊 🚉 ✈️ 🛫 🛬 🛩️ 💺 🛰️ 🚀 🛸 🚁 🛶 ⛵ 🚤 🛥️ 🛳️ ⛴️ 🚢 ⚓ 🪝 ⛽ 🚧 🚦 🚥 🚏 🗺️ 🗿 🗽 🗼 🏰 🏯 🏟️ 🎡 🎢 🎠 ⛲ ⛱️ 🏖️ 🏝️ 🏜️ 🌋 ⛰️ 🏔️ 🗻 🏕️ ⛺ 🛖 🏠 🏡 🏘️ 🏚️ 🏗️ 🏭 🏢 🏬 🏣 🏤 🏥 🏦 🏨 🏪 🏫 🏩 💒 🏛️ ⛪ 🕌 🕍 🛕 🕋 ⛩️ 🛤️ 🛣️ 🗾 🎑 🏞️ 🌅 🌄 🌠 🎇 🎆 🌇 🌆 🏙️ 🌃 🌌 🌉 🌁
        """)),
        EmojiCategory(id: "objects", title: "Objects", symbol: "lightbulb", emoji: list("""
        ⌚ 📱 📲 💻 ⌨️ 🖥️ 🖨️ 🖱️ 🖲️ 🕹️ 🗜️ 💽 💾 💿 📀 📼 📷 📸 📹 🎥 📽️ 🎞️ 📞 ☎️ 📟 📠 📺 📻 🎙️ 🎚️ 🎛️ 🧭 ⏱️ ⏲️ ⏰ 🕰️ ⌛ ⏳ 📡 🔋 🪫 🔌 💡 🔦 🕯️ 🪔 🧯 🛢️ 💸 💵 💴 💶 💷 🪙 💰 💳 🪪 💎 ⚖️ 🪜 🧰 🪛 🔧 🔨 ⚒️ 🛠️ ⛏️ 🪚 🔩 ⚙️ 🪤 🧱 ⛓️ 🧲 🔫 💣 🧨 🪓 🔪 🗡️ ⚔️ 🛡️ 🚬 ⚰️ 🪦 ⚱️ 🏺 🔮 📿 🧿 🪬 💈 ⚗️ 🔭 🔬 🕳️ 🩹 🩺 🩻 🩼 💊 💉 🩸 🧬 🦠 🧫 🧪 🌡️ 🧹 🪠 🧺 🧻 🚽 🚰 🚿 🛁 🛀 🧼 🪥 🪒 🪮 🧽 🪣 🧴 🛎️ 🔑 🗝️ 🚪 🪑 🛋️ 🛏️ 🛌 🧸 🪆 🖼️ 🪞 🪟 🛍️ 🛒 🎁 🎈 🎏 🎀 🪄 🪅 🎊 🎉 🎎 🏮 🎐 🧧 ✉️ 📩 📨 📧 💌 📥 📤 📦 🏷️ 🪧 📪 📫 📬 📭 📮 📯 📜 📃 📄 📑 🧾 📊 📈 📉 🗒️ 🗓️ 📆 📅 🗑️ 📇 🗃️ 🗳️ 🗄️ 📋 📁 📂 🗂️ 🗞️ 📰 📓 📔 📒 📕 📗 📘 📙 📚 📖 🔖 🧷 🔗 📎 🖇️ 📐 📏 🧮 📌 📍 ✂️ 🖊️ 🖋️ ✒️ 🖌️ 🖍️ 📝 ✏️ 🔍 🔎 🔏 🔐 🔒 🔓 👓 🕶️ 🥽 🥼 🦺 👔 👕 👖 🧣 🧤 🧥 🧦 👗 👘 🥻 🩱 🩲 🩳 👙 👚 🪭 👛 👜 👝 🎒 🩴 👞 👟 🥾 🥿 👠 👡 🩰 👢 🪮 👑 👒 🎩 🎓 🧢 🪖 ⛑️ 💄 💍 💼
        """)),
        EmojiCategory(id: "symbols", title: "Symbols", symbol: "heart", emoji: list("""
        🏧 🚮 🚰 ♿ 🚹 🚺 🚻 🚼 🚾 🛂 🛃 🛄 🛅 ⚠️ 🚸 ⛔ 🚫 🚳 🚭 🚯 🚱 🚷 📵 🔞 ☢️ ☣️ ⬆️ ↗️ ➡️ ↘️ ⬇️ ↙️ ⬅️ ↖️ ↕️ ↔️ ↩️ ↪️ ⤴️ ⤵️ 🔃 🔄 🔙 🔚 🔛 🔜 🔝 🛐 ⚛️ 🕉️ ✡️ ☸️ ☯️ ✝️ ☦️ ☪️ ☮️ 🕎 🔯 🪯 ♈ ♉ ♊ ♋ ♌ ♍ ♎ ♏ ♐ ♑ ♒ ♓ ⛎ 🔀 🔁 🔂 ▶️ ⏩ ⏭️ ⏯️ ◀️ ⏪ ⏮️ 🔼 ⏫ 🔽 ⏬ ⏸️ ⏹️ ⏺️ ⏏️ 🎦 🔅 🔆 📶 🛜 📳 📴 ♀️ ♂️ ⚧️ ✖️ ➕ ➖ ➗ 🟰 ♾️ ‼️ ⁉️ ❓ ❔ ❕ ❗ 〰️ 💱 💲 ⚕️ ♻️ ⚜️ 🔱 📛 🔰 ⭕ ✅ ☑️ ✔️ ❌ ❎ ➰ ➿ 〽️ ✳️ ✴️ ❇️ ©️ ®️ ™️ #️⃣ *️⃣ 0️⃣ 1️⃣ 2️⃣ 3️⃣ 4️⃣ 5️⃣ 6️⃣ 7️⃣ 8️⃣ 9️⃣ 🔟 🔠 🔡 🔢 🔣 🔤 🅰️ 🆎 🅱️ 🆑 🆒 🆓 ℹ️ 🆔 Ⓜ️ 🆕 🆖 🅾️ 🆗 🅿️ 🆘 🆙 🆚 🈁 🈂️ 🈷️ 🈶 🈯 🉐 🈹 🈚 🈲 🉑 🈸 🈴 🈳 ㊗️ ㊙️ 🈺 🈵 🔴 🟠 🟡 🟢 🔵 🟣 🟤 ⚫ ⚪ 🟥 🟧 🟨 🟩 🟦 🟪 🟫 ⬛ ⬜ ◼️ ◻️ ◾ ◽ ▪️ ▫️ 🔶 🔷 🔸 🔹 🔺 🔻 💠 🔘 🔳 🔲 🏁 🚩 🎌 🏴 🏳️ 🏳️‍🌈 🏳️‍⚧️ 🏴‍☠️
        """)),
        EmojiCategory(id: "flags", title: "Flags", symbol: "flag", emoji: flags("""
        US GB CA AU NZ IE DE FR ES IT PT NL BE CH AT SE NO DK FI IS PL CZ SK HU RO BG GR TR UA RU HR RS SI BA MK AL EE LV LT BY MD GE AM AZ KZ UZ EG SA AE QA KW BH OM YE JO LB SY IQ IR IL PS MA DZ TN LY SD ET KE TZ UG RW NG GH CI SN CM ZA ZW ZM AO MZ MG IN PK BD LK NP AF CN JP KR KP TW HK MO MN VN TH MY SG ID PH KH LA MM BR AR CL CO PE VE EC BO PY UY MX GT HN SV NI CR PA CU DO HT JM TT PR BS
        """)),
    ]

    /// Emoji that accept Fitzpatrick skin tone modifiers.
    static let skinToneBases: Set<String> = Set(list("""
    👋 🤚 🖐️ ✋ 🖖 🫱 🫲 🫳 🫴 🫷 🫸 👌 🤌 🤏 ✌️ 🤞 🫰 🤟 🤘 🤙 👈 👉 👆 🖕 👇 ☝️ 🫵 👍 👎 ✊ 👊 🤛 🤜 👏 🙌 🫶 👐 🤲 🤝 🙏 ✍️ 💅 🤳 💪 🦵 🦶 👂 🦻 👃 👶 🧒 👦 👧 🧑 👱 👨 🧔 👩 🧓 👴 👵 🙍 🙎 🙅 🙆 💁 🙋 🧏 🙇 🤦 🤷 👮 🕵️ 💂 🥷 👷 🫅 🤴 👸 👳 👲 🧕 🤵 👰 🤰 🫃 🤱 👼 🎅 🤶 🦸 🦹 🧙 🧚 🧛 🧜 🧝 💆 💇 🚶 🧍 🧎 🏃 💃 🕺 🕴️ 🧖 🧗 🏇 🏂 🏌️ 🏄 🚣 🏊 ⛹️ 🏋️ 🚴 🚵 🤸 🤽 🤾 🤹 🧘 🛀 🛌
    """))

    static let skinTones = ["\u{1F3FB}", "\u{1F3FC}", "\u{1F3FD}", "\u{1F3FE}", "\u{1F3FF}"]

    static func skinToneVariants(of emoji: String) -> [String] {
        guard skinToneBases.contains(emoji) else { return [] }
        let base = emoji.replacingOccurrences(of: "\u{FE0F}", with: "")
        return [emoji] + skinTones.map { base + $0 }
    }

    /// Hand-picked keywords that the Unicode names don't cover well.
    static let extraKeywords: [String: [String]] = [
        "love": ["❤️", "😍", "🥰", "😘"], "lol": ["😂", "🤣"], "haha": ["😂", "😆"], "lmao": ["🤣", "😂"],
        "happy": ["😊", "😄"], "sad": ["😢", "😭"], "cry": ["😭", "😢"], "ok": ["👌", "👍"], "okay": ["👌"],
        "yes": ["👍", "✅"], "no": ["🙅", "❌"], "thanks": ["🙏", "😊"], "thank": ["🙏"], "please": ["🙏"],
        "party": ["🎉", "🥳"], "congrats": ["🎉", "🥳"], "congratulations": ["🎉", "🎊"], "birthday": ["🎂", "🎉", "🥳"],
        "fire": ["🔥"], "lit": ["🔥"], "cool": ["😎", "🆒"], "angry": ["😠", "😡"], "mad": ["😡"], "kiss": ["😘", "💋"],
        "hug": ["🤗", "🫂"], "sleep": ["😴", "💤"], "tired": ["😩", "😴"], "think": ["🤔"], "hmm": ["🤔"],
        "wow": ["😮", "🤩"], "omg": ["😱", "😮"], "scared": ["😨", "😱"], "sick": ["🤒", "🤢"], "money": ["💰", "💵", "🤑"],
        "coffee": ["☕"], "beer": ["🍺", "🍻"], "wine": ["🍷"], "pizza": ["🍕"], "cake": ["🎂", "🍰"], "dog": ["🐶", "🐕"],
        "cat": ["🐱", "🐈"], "sun": ["☀️", "🌞"], "rain": ["🌧️", "☔"], "snow": ["❄️", "☃️"], "car": ["🚗"],
        "home": ["🏠"], "work": ["💼"], "music": ["🎵", "🎶"], "phone": ["📱"], "call": ["📞"], "heart": ["❤️"],
        "strong": ["💪"], "clap": ["👏"], "pray": ["🙏"], "hi": ["👋"], "hello": ["👋"], "bye": ["👋"],
        "eyes": ["👀"], "dead": ["💀"], "skull": ["💀"], "poop": ["💩"], "100": ["💯"], "star": ["⭐", "🌟"],
        "good": ["👍", "👌"], "great": ["👍", "🙌"], "awesome": ["🙌", "🤩"], "sorry": ["😔", "🙏"], "food": ["🍔", "🍕"],
        "hungry": ["😋", "🍔"], "yum": ["😋"], "delicious": ["😋"], "flower": ["🌸", "🌹"], "gift": ["🎁"],
        "christmas": ["🎄", "🎅"], "halloween": ["🎃", "👻"], "beach": ["🏖️", "🌊"], "plane": ["✈️"], "travel": ["✈️", "🌍"],
        "game": ["🎮"], "soccer": ["⚽"], "football": ["🏈", "⚽"], "basketball": ["🏀"], "win": ["🏆"], "winner": ["🏆"],
        "smile": ["😊", "😄"], "laugh": ["😂", "😆"], "wink": ["😉"], "shock": ["😱"], "facepalm": ["🤦"], "shrug": ["🤷"],
        "sparkle": ["✨"], "magic": ["✨", "🪄"], "rocket": ["🚀"], "idea": ["💡"], "check": ["✅"], "done": ["✅"],
        "time": ["⏰"], "book": ["📚"], "school": ["🏫", "📚"], "baby": ["👶"], "family": ["👪"], "friend": ["🤝"],
        "usa": ["🇺🇸"], "uk": ["🇬🇧"], "uae": ["🇦🇪"], "ksa": ["🇸🇦"],
    ]

    static let all: [String] = categories.flatMap { $0.emoji }

    static let names: [String: String] = Dictionary(all.map { ($0, name(of: $0)) }, uniquingKeysWith: { a, _ in a })

    /// Lowercased name words -> emoji, built from Apple's Unicode name transform.
    static let keywordIndex: [String: [String]] = {
        var index: [String: [String]] = [:]
        for e in all {
            for word in (names[e] ?? "").split(separator: " ") {
                let w = String(word)
                guard w.count > 2, !["face", "flag", "islands", "with", "and", "sign", "symbol", "the", "of"].contains(w) else { continue }
                if index[w]?.contains(e) != true { index[w, default: []].append(e) }
            }
        }
        for (k, v) in extraKeywords { index[k] = v + (index[k] ?? []).filter { !v.contains($0) } }
        for (k, v) in ArabicData.emojiKeywords { index[k] = v }
        return index
    }()

    /// "egypt مصر" for 🇪🇬: the Unicode name of a flag is only "regional indicator symbol letter e…".
    private static func flagName(_ emoji: String) -> String? {
        let scalars = emoji.unicodeScalars
        guard scalars.count == 2, scalars.allSatisfy({ (0x1F1E6...0x1F1FF).contains($0.value) }) else { return nil }
        let code = String(String.UnicodeScalarView(scalars.compactMap { Unicode.Scalar($0.value - 0x1F1E6 + 65) }))
        let names = [english, arabic].compactMap { $0.localizedString(forRegionCode: code)?.lowercased() }
        return (names + ["flag"]).joined(separator: " ")
    }
    private static let english = Locale(identifier: "en"), arabic = Locale(identifier: "ar")

    static func name(of emoji: String) -> String {
        if let flag = flagName(emoji) { return flag }
        let s = NSMutableString(string: emoji) as CFMutableString
        CFStringTransform(s, nil, kCFStringTransformToUnicodeName, false)
        // "\N{GRINNING FACE}\N{VARIATION SELECTOR-16}" -> "grinning face"
        return (s as String)
            .replacingOccurrences(of: "\\N{VARIATION SELECTOR-16}", with: "")
            .replacingOccurrences(of: "\\N{ZERO WIDTH JOINER}", with: " ")
            .replacingOccurrences(of: "\\N{", with: " ")
            .replacingOccurrences(of: "}", with: " ")
            .lowercased()
            .trimmingCharacters(in: .whitespaces)
    }

    static func suggestions(for word: String) -> [String] {
        let w = word.lowercased()
        guard w.count >= 2 else { return [] }
        return Array((keywordIndex[w] ?? []).prefix(3))
    }

    static func search(_ query: String) -> [String] {
        let terms = query.lowercased().split(separator: " ").map(String.init)
        guard !terms.isEmpty else { return [] }
        // Hand-picked matches, then whole words, then words starting with what was typed so far.
        // Never the middle of a word: "ok" isn't "broken".
        var results = terms.count == 1 ? keywordIndex[terms[0]] ?? [] : []
        var seen = Set(results), starts: [String] = []
        for e in all where !seen.contains(e) {
            let words = searchWords[e] ?? []
            guard terms.allSatisfy({ t in words.contains { $0.hasPrefix(t) } }) else { continue }
            seen.insert(e)
            if terms.allSatisfy(words.contains) { results.append(e) } else { starts.append(e) }
        }
        results += starts
        return results.isEmpty ? keywordIndex[terms[0]] ?? [] : results
    }

    /// Every word each emoji can be found by: its name plus the hand-picked keywords.
    static let searchWords: [String: [String]] = {
        var words = names.mapValues { $0.split(whereSeparator: { $0 == " " || $0 == "-" }).map(String.init) }
        for (key, emoji) in extraKeywords { for e in emoji { words[e, default: []].append(key) } }
        for (key, emoji) in ArabicData.emojiKeywords { for e in emoji { words[e, default: []].append(key) } }
        return words
    }()

    private static func list(_ s: String) -> [String] {
        s.split(whereSeparator: { $0 == " " || $0 == "\n" }).map(String.init)
    }

    private static func flags(_ s: String) -> [String] {
        list(s).map { code in
            String(String.UnicodeScalarView(code.unicodeScalars.compactMap {
                Unicode.Scalar(0x1F1E6 + $0.value - 65)
            }))
        }
    }
}

enum Kaomoji {
    static let groups: [(String, [String])] = [
        ("Happy", ["(◕‿◕)", "(＾▽＾)", "(*^‿^*)", "ヽ(•‿•)ノ", "(≧▽≦)", "(ﾉ◕ヮ◕)ﾉ*:･ﾟ✧", "٩(◕‿◕)۶", "(✿◠‿◠)", "＼(^o^)／", "(•‿•)", "(^_^)", "^_^", ":-)", ":D", "XD", ";-)"]),
        ("Love", ["(♡˙︶˙♡)", "(っ˘з(˘⌣˘ )", "(´｡• ω •｡`) ♡", "♡(˃͈ દ ˂͈ ༶ )", "(づ￣ ³￣)づ", "<3", "(*˘︶˘*).｡.:*♡"]),
        ("Sad", ["(╥_╥)", "(T_T)", "(ಥ﹏ಥ)", "(._.)", "(︶︹︺)", "(´；ω；`)", ":-(", ":'("]),
        ("Angry", ["(╬ಠ益ಠ)", "(ノಠ益ಠ)ノ彡┻━┻", "(¬_¬)", "ಠ_ಠ", "(╯°□°)╯︵ ┻━┻", ">:("]),
        ("Other", ["¯\\_(ツ)_/¯", "( ͡° ͜ʖ ͡°)", "(⌐■_■)", "(☞ﾟヮﾟ)☞", "┬─┬ノ( º _ ºノ)", "(•_•)", "(o_O)", "(⊙_⊙)", "(-_-)zzz", "ʕ•ᴥ•ʔ", "(=^･ω･^=)", ":-P", ":-O", "B-)"]),
    ]
}
