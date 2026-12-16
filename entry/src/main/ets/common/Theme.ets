export class AppColors {
  static readonly BG: string = '#F8F4EF';
  static readonly BG_TOP: string = '#FFFDF9';
  static readonly BG_BOTTOM: string = '#EEF3EF';
  static readonly ORB_PEACH: string = '#99F2B6A0';
  static readonly ORB_GOLD: string = '#80F7D7A6';
  static readonly ORB_ROSE: string = '#73EBADB0';
  static readonly ORB_MINT: string = '#66B8DCCB';
  static readonly SURFACE: string = '#1FFFFFFF';
  static readonly SURFACE_2: string = '#17FFFFFF';
  static readonly GLASS: string = '#1FFFFFFF';
  static readonly GLASS_STRONG: string = '#2EFFFFFF';
  static readonly GLASS_BORDER: string = '#00FFFFFF';
  static readonly PRIMARY_EDGE: string = '#00B5503A';
  static readonly SUCCESS_EDGE: string = '#002D7357';
  static readonly WARN_EDGE: string = '#00D28D55';
  static readonly DANGER_EDGE: string = '#00AD423A';
  static readonly SHADOW: string = '#306D3C2E';
  static readonly TEXT: string = '#211A17';
  static readonly MUTED: string = '#756B64';
  static readonly PRIMARY: string = '#B5503A';
  static readonly PRIMARY_DARK: string = '#873728';
  static readonly PRIMARY_SOFT: string = '#29B5503A';
  static readonly ON_PRIMARY: string = '#FFFFFF';
  static readonly ACCENT: string = '#D28D55';
  static readonly ACCENT_SOFT: string = '#2BD28D55';
  static readonly ACCENT_TEXT: string = '#84530F';
  static readonly SUCCESS: string = '#2D7357';
  static readonly SUCCESS_BG: string = '#262D7357';
  static readonly WARN: string = '#8A5917';
  static readonly WARN_BG: string = '#2BD28D55';
  static readonly DANGER: string = '#AD423A';
  static readonly DANGER_BG: string = '#29AD423A';
  static readonly BORDER: string = '#40B8A89A';
  static readonly INFO_BG: string = '#1FFFFFFF';
}

// 清澈透明材质：不使用背景模糊，不加描边；仅靠高透明色材、全圆角和柔和阴影分出层次。
export class AppGlass {
  // BLUR 仅为兼容旧调用点保留；实际值为 NONE，运行时不会产生任何磨砂或背景模糊。
  static readonly BLUR: BlurStyle = BlurStyle.NONE;
  static readonly EDGE: string = '#00FFFFFF';
  static readonly EDGE_STRONG: string = '#00FFFFFF';
  static readonly TINT: string = '#22FFFFFF';
  static readonly TINT_PRIMARY: string = '#30B5503A';
  static readonly TINT_SUCCESS: string = '#2E2D7357';
  static readonly TINT_WARN: string = '#33D28D55';
  static readonly TINT_DANGER: string = '#33AD423A';
  static readonly CARD_CLEAR: string = '#24FFFFFF';
  static readonly CARD_CLEAR_SOFT: string = '#1CFFFFFF';
  static readonly FIELD_CLEAR: string = '#2EFFFFFF';
  static readonly WELL_CLEAR: string = '#1AFFFFFF';
  static readonly WARN_WASH: string = '#29D28D55';
  static readonly DANGER_WASH: string = '#29AD423A';
  static readonly PRIMARY_WASH: string = '#24B5503A';
  static readonly SUCCESS_WASH: string = '#242D7357';
  static readonly ON_DARK: string = '#FFF9F4';
  static readonly ON_DARK_MUTED: string = '#D9CFC7';
  static readonly ON_DARK_PRIMARY: string = '#FFD9CC';
  static readonly ON_DARK_DANGER: string = '#FFD0C8';
  static readonly DIALOG_DARK: string = '#D91E1B1A';
  static readonly DIALOG_TINT: string = '#2EFFFFFF';
  static readonly DIALOG_TINT_PRIMARY: string = '#40C36A52';
  static readonly DIALOG_TINT_DANGER: string = '#3DCC6257';
  static readonly CONTROL_RADIUS: number = 24;
  static readonly CARD_RADIUS: number = 28;
  static readonly BORDER_WIDTH: number = 0;
  static readonly EMPHASIS_WIDTH: number = 1.5;
  static readonly CONTROL_SHADOW_RADIUS: number = 20;
  static readonly CONTROL_SHADOW_COLOR: string = '#3D5A382A';
  static readonly CONTROL_SHADOW_Y: number = 10;
  static readonly SHADOW_RADIUS: number = 24;
  static readonly SHADOW_COLOR: string = '#2E5A382A';
  static readonly SHADOW_Y: number = 12;
}

export class AppText {
  static readonly DISCLAIMER: string =
    '本应用只帮您核对和提醒，不诊断、不推荐处方药。用药有疑问，请咨询医生或药师。';
  static readonly DEMO_DATA_NOTE: string =
    '演示版内置的是简化说明书数据，仅用于展示核对流程，不能替代药品说明书和医嘱。';
}
