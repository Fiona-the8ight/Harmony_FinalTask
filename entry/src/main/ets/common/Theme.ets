export class AppColors {
  static readonly BG: string = '#F8F4EF';
  static readonly BG_TOP: string = '#FFFDF9';
  static readonly BG_BOTTOM: string = '#EEF3EF';
  static readonly ORB_PEACH: string = '#99F2B6A0';
  static readonly ORB_GOLD: string = '#80F7D7A6';
  static readonly ORB_ROSE: string = '#73EBADB0';
  static readonly ORB_MINT: string = '#66B8DCCB';
  static readonly SURFACE: string = '#C7FFFFFF';
  static readonly SURFACE_2: string = '#8FFFFFFF';
  static readonly GLASS: string = '#9EFFFFFF';
  static readonly GLASS_STRONG: string = '#D9FFFFFF';
  static readonly GLASS_BORDER: string = '#D9FFFFFF';
  static readonly PRIMARY_EDGE: string = '#CCB5503A';
  static readonly SUCCESS_EDGE: string = '#CC2D7357';
  static readonly WARN_EDGE: string = '#CCD28D55';
  static readonly DANGER_EDGE: string = '#CCAD423A';
  static readonly SHADOW: string = '#1F6D3C2E';
  static readonly TEXT: string = '#211A17';
  static readonly MUTED: string = '#756B64';
  static readonly PRIMARY: string = '#B5503A';
  static readonly PRIMARY_DARK: string = '#873728';
  static readonly PRIMARY_SOFT: string = '#F4DED6';
  static readonly ON_PRIMARY: string = '#FFFFFF';
  static readonly ACCENT: string = '#D28D55';
  static readonly ACCENT_SOFT: string = '#F9E8D3';
  static readonly ACCENT_TEXT: string = '#84530F';
  static readonly SUCCESS: string = '#2D7357';
  static readonly SUCCESS_BG: string = '#DFF0E6';
  static readonly WARN: string = '#8A5917';
  static readonly WARN_BG: string = '#F9E9CE';
  static readonly DANGER: string = '#AD423A';
  static readonly DANGER_BG: string = '#F8E1DE';
  static readonly BORDER: string = '#40B8A89A';
  static readonly INFO_BG: string = '#B8FFFFFF';
}

// 所有玻璃控件共用同一套材质、描边、圆角与阴影参数。
export class AppGlass {
  static readonly BLUR: BlurStyle = BlurStyle.COMPONENT_THICK;
  static readonly EDGE: string = '#BFFFFFFF';
  static readonly EDGE_STRONG: string = '#E6FFFFFF';
  static readonly TINT: string = '#40FFFFFF';
  static readonly TINT_PRIMARY: string = '#30B5503A';
  static readonly TINT_SUCCESS: string = '#2E2D7357';
  static readonly TINT_WARN: string = '#30D28D55';
  static readonly TINT_DANGER: string = '#2EAD423A';
  static readonly CONTROL_RADIUS: number = 24;
  static readonly CARD_RADIUS: number = 28;
  static readonly BORDER_WIDTH: number = 1;
  static readonly EMPHASIS_WIDTH: number = 1.5;
  static readonly CONTROL_SHADOW_RADIUS: number = 18;
  static readonly CONTROL_SHADOW_COLOR: string = '#2B5A382A';
  static readonly CONTROL_SHADOW_Y: number = 8;
  static readonly SHADOW_RADIUS: number = 20;
  static readonly SHADOW_COLOR: string = '#1F6D3C2E';
  static readonly SHADOW_Y: number = 8;
}

export class AppText {
  static readonly DISCLAIMER: string =
    '本应用只帮您核对和提醒，不诊断、不推荐处方药。用药有疑问，请咨询医生或药师。';
  static readonly DEMO_DATA_NOTE: string =
    '演示版内置的是简化说明书数据，仅用于展示核对流程，不能替代药品说明书和医嘱。';
}
