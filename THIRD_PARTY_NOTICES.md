# 第三方开源项目与许可证

五味字典使用以下开源项目或数据。各项目的原始许可证文件随仓库保留，并优先适用于对应目录和派生数据。

| 项目或资源 | 用途 | 许可证文件 |
| --- | --- | --- |
| chinese-dictionary | 汉字、词语与释义数据 | `Aatime/chinese-dictionary-main/LICENSE` |
| chinese-poetry | 诗词数据 | `Aatime/chinese-poetry-master/LICENSE` |
| chinese-ancient-poetry-translation | 诗词原文、翻译、注释、背景与赏析 | `Aatime/chinese-ancient-poetry-translation-master/LICENSE`（GPL-3.0） |
| chinese-classical-corpus | 四书结构化原文 | `Aatime/chinese-classical-corpus-main/LICENSE`（结构化输出 CC0-1.0） |
| NiuTrans/Classical-Modern | 古籍原文与现代文对齐翻译 | `Aatime/Classical-Modern-data/LICENSE`（MIT） |
| Make Me a Hanzi | 汉字笔顺与字形数据 | `Aatime/makemeahanzi-master/COPYING`、`Aatime/makemeahanzi-master/LGPL`、`Aatime/makemeahanzi-master/APL/english/ARPHICPL.TXT` |
| OpenCC 数据 | 简繁字符转换 | `assets/data/opencc/LICENSE` |
| Rime 五笔字型 | 五笔 86 单字全码 | `Aatime/rime-wubi/LICENSE` |
| Noto Sans CJK SC | Web 中文字体 | `web/fonts/OFL.html` |
| Unicode 17.0 Unihan | 生僻字的部首、笔画和拼音索引补录 | `assets/data/UNICODE-LICENSE.txt` |

Flutter/Dart 依赖及其版本记录在 `pubspec.yaml` 与 `pubspec.lock` 中；依赖包的许可证由各包作者分别授予。

## 2026-10-29：文化页韵书

新增 `assets/data/rhyme_books/`，六部资源的来源、固定版本和授权说明随各书目录内的“版本与来源”提供。平水韵、四库全书本中原音韵来自中文维基文库，署名原作者及页面贡献者，整理成果依 [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) 共享。词林正韵、佩文诗韵释要取自 hantang/rhyme 固定提交，整理文本依 [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) 共享。处理仅为分节、去除网页/排版标记及显示层简繁转换；来源快照保存在 `transolute/韵书资源_2026-10-28/`。

御定佩文韵府来自 kanripo/KR3k0059 文渊阁四库全书本文本，原作公有领域，未确认数字整理成果的单独许可。中华通韵现用文字底本为 hantang/rhyme 同一固定提交所附 Word 试行稿，封面 GF 0000－2019、日期占位；保留起草单位及来源，未将其冒充正式标准扫描本的逐字校定版。整理包括韵目声调分组与字形注释关联，保留 7,730 个不同韵字。此前扫描图片方案已撤除，PDF 仅留作底本；不宣称获得额外再发布许可。上述授权未确认事项在交付文档中记录；不据此改变代码或其他资源的许可。未使用已发现缺“上声三讲”的 105 部字表，也未打包辅助第三方机读词林数据。
# 2026-10-26 文化页古籍原文更新

文化页现存十二部古籍的原文整理自中文维基文库。古代作者及作品信息、逐页链接、修订号、获取日期和快照校验值见 `docs/古籍原文替换_2026-10-26/sources.json`。署名：各古代作品作者及中文维基文库相关页面贡献者；贡献记录可由清单中的固定修订页进入页面历史查看。

古代作品原文本身属于公有领域；本项目对维基文库编辑贡献按 [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) 保留署名、许可链接及相同方式共享条件。本次原文整理进行了去除页眉页脚、校记及注文，提取主文字形、调整分段和标点等处理；可复用的原文整理 JSON 随本项目提供，并依上述许可共享。此前译文保留原有来源记录。

同日另将七部古注整理为应用现有赏析字段的长文本。署名朱熹、王弼、《十一家注孙子》各注家、《鬼谷子》旧题陶弘景及底本校案作者、宗泐和如玘，以及各来源页面的维基文库贡献者。逐页修订号、来源链接及快照校验值见 `docs/古注长文本实装_2026-10-26/sources.json`；固定修订可用 `https://zh.wikisource.org/w/index.php?oldid=修订号` 查看。处理包括去除导航模板、保留经文和注文、将注文模板转为文本标记、截去王弼本后附跋及音义。整理后的古注资源同样按 CC BY-SA 4.0 共享；未据此变更项目其他代码的许可。

后续补入《易传》赏析的《周易正义》98个分节：王弼、韩康伯注，孔颖达疏，中文维基文库各页贡献者编校。固定修订、快照哈希与来源见 `docs/古籍译注全覆盖推进_2026-10-26/易传注疏来源.json`。处理为移除导航、将经注疏模板转为文本并合并分节；保留正文和历史注疏，不据此改写《易传》原文或生成现代译文。该整理数据按 CC BY-SA 4.0 保留署名和相同方式共享条件。


## 2026-10-26：11部古籍独立译注替换

当前11部独立古籍的3658段中文译文已全部替换为AI独立撰写稿，逐段注释同由AI撰写，均待人工审校。旧NiuTrans译文及历史现代出版物来源记录仅留在本地备份、审计，不再作为这11部的现用译文。原文、公版古注赏析的来源与署名保持。此说明不覆盖诗词或其他独立资源。

《棋经十三篇》计筹术语“溢、芇”及“胜不言、败不语”释义核对宋刘仲甫《棋诀》附《论棋诀要杂说》公版古注；转录参考维基文库固定版本：https://zh.wikisource.org/w/index.php?title=棋訣&oldid=519784 。基础古文为公版，维基文库的编辑贡献遵循其署名相同方式共享条款；本项目未将商业现代译文用作本轮写作底稿。独立译注、限度与核验记录见 docs/独立译注_2026-10-26/全覆盖实装记录.md。

## 普通话单字发音

单字使用 [audio-cmn 的普通话音节录音](https://github.com/hugolpz/audio-cmn/tree/f759a0f18f27690742957619e1248ed91e9b3f2c/24k-abr/syllabs)。录音者为 Chen Wang，Hugo Lopez 负责整理与压缩，Nicolas Vion 提供录音技术支持。上游标注 [CC BY-SA](https://github.com/hugolpz/audio-cmn/blob/f759a0f18f27690742957619e1248ed91e9b3f2c/README.md#license)。随应用分发的子集仅筛选和调整文件名，音频未重编码，署名随资源保存在 `assets/audio/mandarin_syllables/CREDITS.txt`。
