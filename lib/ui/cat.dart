const catFace = 'assets/img/face.webp';
const catIcon = 'assets/img/icon.webp';
const catSheet = 'assets/img/sheet.jpg';
const appIcon = 'assets/img/app_icon.png';

String sticker(String name) => 'assets/img/st/$name.webp';

const stickerNames = [
  'wave',
  'ok',
  'paw',
  'calm',
  'hug',
  'laugh',
  'proud',
  'please',
  'think',
  'study',
  'tired',
  'sleep',
  'oops',
  'shock',
  'box',
];

/// 表情面板与角色卡表情墙的顺序（和原型一致）
const stickerOrder = [
  'wave',
  'ok',
  'proud',
  'laugh',
  'calm',
  'think',
  'paw',
  'hug',
  'please',
  'oops',
  'shock',
  'tired',
  'sleep',
  'study',
  'box',
];

/// 15 张表情包的中文名
const stickerLabels = <String, String>{
  'wave': '招手',
  'ok': '好哒',
  'proud': '棒棒哒',
  'laugh': '开心',
  'calm': '本猫在',
  'think': '想想',
  'paw': '本猫陪你',
  'hug': '抱抱',
  'please': '委屈',
  'oops': '喵…',
  'shock': '真的假的',
  'tired': '摆烂',
  'sleep': '睡了',
  'study': '学习喵',
  'box': '躲起来',
};

String stickerLabel(String name) => stickerLabels[name] ?? name;
