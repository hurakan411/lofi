import Foundation

struct CollectionStory: Equatable {
    struct Chapter: Identifiable, Equatable {
        let rank: Int
        let title: String
        let text: String
        var id: Int { rank }
    }

    var world: FocusWorld = .rooftop
    let title: String
    private let chapters: [Chapter]

    /// The reader uses this gate for titles as well as chapter text.
    func chapter(at rank: Int, unlockedRank: Int) -> Chapter? {
        guard rank >= 1, rank <= min(5, unlockedRank) else { return nil }
        return chapters.first { $0.rank == rank }
    }

    static var rainyTrain: CollectionStory {
        provisional(.rainyTrain, title: "雨のあいだの数ページ", scenes: [
            ("窓の雨", "窓を打ったしずくが合流して、ガラスの端へ流れていく。"),
            ("しおりの先", "女の子がページをめくった。乗ってから、もう三枚も読んでいる。"),
            ("となりの寝息", "となりの猫が一度だけあくびをして、また丸くなった。"),
            ("揺れる車内", "吊り革が揺れる。女の子は本の続きを読みながら、次の駅を待った。"),
            ("街の灯り", "窓の外にネオンが流れ始めた。女の子は本を閉じ、しばらく街を眺めた。"),
        ])
    }

    static var mathematics: CollectionStory {
        provisional(.mathematics, title: "式のつづき", scenes: [
            ("黒板の左上", "少年は黒板の左上に最初の式を書いた。チョークの粉が袖に落ちた。"),
            ("色が変わるまで", "フラスコをひと振りする。液体の色が変わり、少年はさっきの式を見直した。"),
            ("上の階へ", "階段を上がった少年は、別の黒板を前に足を止めた。試したい式がひとつ増えた。"),
            ("波形を見比べる", "PCに出た波形と黒板の式を見比べて、少年はもう一度だけ条件を変えた。"),
            ("測定台の答え", "リフトが試料を上の測定台へ運ぶ。結果が出ると、少年は最初の式の横に小さく丸をつけた。"),
        ])
    }

    static var higurashi: CollectionStory {
        provisional(.higurashi, title: "夕暮れに冷えるもの", scenes: [
            ("岩の上の瓶", "夕暮れの光がビー玉を透かす。岩の上のラムネ瓶には、小さな泡が上がっていた。"),
            ("木桶の水", "竹筒から水が注がれ、木桶に細かな波紋が広がった。ラムネの瓶は縁に斜めに寄りかかっている。"),
            ("岩間の冷やし場", "岩の間から落ちる水の向こうに、西瓜が浮かんでいる。乾いた板の上には、冷えたラムネが一本。"),
            ("橋の上の風鈴", "太鼓橋の上を風が通り、風鈴が一度鳴った。橋の下では小魚が水の光を横切る。"),
            ("岩窟の縁側", "縁側で古い扇風機が首を振る。水の音が奥へ遠のくような静けさの中で、ひぐらしがまた鳴き始めた。"),
        ])
    }

    static var baysideRecordShop: CollectionStory {
        provisional(.baysideRecordShop, title: "海沿いの帰り道", scenes: [
            ("扉のベル", "店の扉が風に押され、ベルが鳴った。ガラス越しに、昨日も見かけたレコードが並んでいる。"),
            ("カーブの先", "車が二台、店の前を通り過ぎた。赤いテールランプは、カーブの先で見えなくなった。"),
            ("電柱の見張り番", "窓の向こうに人影が現れた。電柱のカラスも、同じ方を見て首をかしげた。"),
            ("防波堤の灯り", "波が堤防に当たり、湾に船の灯りが伸びる。屋上の少年はその光を目で追った。"),
            ("空を横切る音", "白い飛行機が夕焼けを横切った。通りが静かになると、店のベルがもう一度鳴った。"),
        ])
    }

    private static func provisional(_ world: FocusWorld, title: String,
                                    scenes: [(title: String, text: String)]) -> CollectionStory {
        CollectionStory(world: world, title: L10n.text("{0}（仮）", L10n.text(title)),
                        chapters: scenes.enumerated().map { index, scene in
                            Chapter(rank: index + 1, title: L10n.text(scene.title), text: L10n.text(scene.text))
                        })
    }

    static var aquarium: CollectionStory { CollectionStory(world: .aquarium, title: L10n.text("夜勤のもうひとり"), chapters: [
        .init(rank: 1, title: L10n.text("終わるまで、そこにいるの？"), text: L10n.text("story.aquarium.1.body", fallback: """
        ノートに一行書くたび、足元で羽がぱたぱた動く。

        「まだ終わらないよ」

        女性が声をかけても、ペンギンは見上げたまま。机のサンプル瓶から、小さな気泡がひとつ上がった。

        今夜の点検記録は、まだ書き始めたばかりだった。
        """)),
        .init(rank: 2, title: L10n.text("ポンプの返事"), text: L10n.text("story.aquarium.2.body", fallback: """
        濾過ポンプの低い音が、いつもの調子で続いている。

        女性は耳を澄まし、ノートに丸をつけた。その瞬間、ペンギンが羽を広げる。

        「そこは異常なし、ってこと？」

        もう一度、ぱたぱた。

        女性は笑って、次の項目へペンを進めた。
        """)),
        .init(rank: 3, title: L10n.text("小さな見落とし"), text: L10n.text("story.aquarium.3.body", fallback: """
        小水槽の魚たちは、今日もよく泳いでいる。水は澄んでいて、気泡も途切れない。

        女性が「異常なし」と書きかけたところで、ペンギンが大きく羽を動かした。

        「……あ、水温を書くの忘れてた」

        数字を埋めると、羽の動きがおさまった。

        偶然だろうけれど、少しだけ助かった。
        """)),
        .init(rank: 4, title: L10n.text("空いたままの欄"), text: L10n.text("story.aquarium.4.body", fallback: """
        クラゲはゆっくり傘を動かし、通路には水の光が揺れている。

        点検の欄は、ほとんど埋まった。それでもペンギンは帰らない。

        女性はノートを見直した。記入漏れはない。残っているのは、最後の署名だけ。

        「……もしかして、名前も書いてほしいの？」

        足元で、今夜いちばん大きく羽が開いた。
        """)),
        .init(rank: 5, title: L10n.text("担当者、二名"), text: L10n.text("story.aquarium.5.body", fallback: """
        大水槽では、魚群がほどけては集まり、その間をエイが悠々と泳いでいた。

        女性は最後の確認を終え、担当者の欄に自分の名前を書く。その隣に、小さく「ペンギン」と書き足した。

        ぱたぱたしていた羽が、ようやくおさまる。

        「明日も来る？」

        ペンギンは、また女性を見上げた。

        女性は備考欄に、一行だけ加えた。

        『もう一名、明日も出勤の予定。』
        """))
    ]) }

    static var shrine: CollectionStory { CollectionStory(world: .shrine, title: L10n.text("もうひとつだけ"), chapters: [
        .init(rank: 1, title: L10n.text("ひとつだけ"), text: L10n.text("story.shrine.1.body", fallback: """
        水の落ちる音が、一定の間隔で続いている。
        赤い葉が一枚、水面をゆっくり回った。

        「ひとつだけ、お願いしてもいいですか」

        どこかで声がした。
        少し間を置いて、別の声が答える。

        「ひとつなら。順番に、どうぞ」
        """)),
        .init(rank: 2, title: L10n.text("小さな申請"), text: L10n.text("story.shrine.2.body", fallback: """
        狐の面の女の子は、申請書を帳面に写していた。
        ここでの仕事は、神様たちのお願いを受け付けることだ。

        今日の一枚目には、こうある。
        『小さなお社を、ひとつお願いします』

        女の子は「ひとつ」と書き留める。
        次の紙にも、その次の紙にも、同じお願い。

        筆を置き、腕を組む。
        みんな、ずいぶん遠慮深い。

        そう思って、また筆を取った。
        """)),
        .init(rank: 3, title: L10n.text("通るところ"), text: L10n.text("story.shrine.3.body", fallback: """
        次の申請には、お願いがひとつ書き足されていた。
        『お社へ行ける道も、お願いします』

        たしかに、行けなければ困る。
        女の子は帳面に「道」と加えた。

        参道では、白い狐が奥を見ている。
        もう一匹は寝そべったまま、尻尾を揺らしていた。

        道を使うのは、神様だけではなさそうだ。
        女の子は、道幅の欄を少し広く書き直した。
        """)),
        .init(rank: 4, title: L10n.text("入口もひとつ"), text: L10n.text("story.shrine.4.body", fallback: """
        道の次は、入口の相談だった。
        『自分のお社がどこか、わかるようにしたいのです』

        そこで鳥居をひとつ。
        鈴もひとつ。紙垂も忘れずに。

        風が通ると、鈴が鳴った。
        女の子が顔を上げる。鳥居の向こうに、お社が見える。

        これなら迷わない。
        ほっとしたところへ、新しい申請書が届いた。

        『うちにも、同じものをひとつ』
        """)),
        .init(rank: 5, title: L10n.text("帳面の続き"), text: L10n.text("story.shrine.5.body", fallback: """
        女の子は、帳面から顔を上げた。

        お社。鳥居。その上にも、お社。
        階段の先から、さらに階段が続いている。
        渡り廊下には、お面をつけた人たちが行き交っていた。

        みんなの「ひとつだけ」を受け付けていたら、こんなに高くなっていた。

        女の子は帳面を最初からめくった。
        お社の数と、鳥居の数。道と階段は、別に数えたほうがいい。

        そのとき、また声がした。
        「ひとつだけ、お願いしてもいいですか」

        女の子は筆を置き、上の上まで見上げた。
        今日は、先に確認しておこう。

        「全部でいくつですか」
        """))
    ]) }

    static var rooftop: CollectionStory { CollectionStory(title: L10n.text("夜にちょうどいい広告"), chapters: [
        .init(rank: 1, title: L10n.text("もう一案"), text: L10n.text("story.rooftop.1.body", fallback: """
        灯りがついた。

        「もう少し、目を引く感じでお願いします」

        届いた修正依頼を思い出して、彼女はため息をついた。今日、三度目の修正だった。
        """)),
        .init(rank: 2, title: L10n.text("派手にすれば？"), text: L10n.text("story.rooftop.2.body", fallback: """
        空中ディスプレイで、制作中の広告を動かす。

        色を増やす。文字を大きくする。点滅も速くする。

        確かに目は引く。
        でも、十秒見ているだけで疲れた。

        彼女は、追加したものを一つずつ消した。
        """)),
        .init(rank: 3, title: L10n.text("眺めていられる動き"), text: L10n.text("story.rooftop.3.body", fallback: """
        考えがまとまらず、椅子にもたれる。

        鉢植えの葉が、風に揺れていた。
        派手な動きではないのに、つい目で追ってしまう。

        彼女は画面に向き直り、図形が回る速さを落とした。
        少し動いて、少し休む。それだけにしてみた。
        """)),
        .init(rank: 4, title: L10n.text("誰かの窓の向こう"), text: L10n.text("story.rooftop.4.body", fallback: """
        広告の明るさを決めかねて、外を見る。

        向かいには、まだ起きている人の窓。
        もう電気の消えた部屋もある。

        この広告も、誰かの窓から毎晩見えることになる。

        彼女は白い光を弱めた。
        夜中に目に入っても、まぶしくないくらいまで。
        """)),
        .init(rank: 5, title: L10n.text("街に出してみる"), text: L10n.text("story.rooftop.5.body", fallback: """
        完成案を、実際の看板で試す時間になった。

        遠くの大きな看板に、二つの四角が浮かぶ。
        ゆっくり回って、形を変える。

        周りは文字や映像でいっぱいだった。
        その中では、静かな動きがかえってよく見えた。

        依頼主から返事が来る。

        「これ、つい見ちゃいますね。これでお願いします」

        彼女はようやく、作業ファイルに「完成」と名前をつけた。
        """))
    ]) }
}

extension CollectionEntry {
    var story: CollectionStory? {
        world?.story
    }
}
