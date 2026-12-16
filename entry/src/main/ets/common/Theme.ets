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

  // 水滴体积层：只使用无模糊的透明渐变。顶部是宽而柔的受光高光，
  // 中段恢复清澈透底，下缘先折射出同色深边、再以窄亮边收口，形成凸起的玻璃厚度。
  static dropNeutral(): LinearGradientOptions {
    return {
      angle: 155,
      colors: [
        ['#8AFFFFFF', 0], ['#42FFFFFF', 0.2], ['#08FFFFFF', 0.48],
        ['#0AA89486', 0.68], ['#2BA89486', 0.89], ['#62FFFFFF', 1]
      ]
    };
  }

  static dropPrimary(): LinearGradientOptions {
    return {
      angle: 155,
      colors: [
        ['#8AFFF7F0', 0], ['#42FFFFFF', 0.2], ['#08FFFFFF', 0.48],
        ['#18A84B37', 0.68], ['#32A64534', 0.89], ['#66FFE7DB', 1]
      ]
    };
  }

  static dropSuccess(): LinearGradientOptions {
    return {
      angle: 155,
      colors: [
        ['#89F4FFF9', 0], ['#3DFFFFFF', 0.2], ['#08FFFFFF', 0.48],
        ['#1C246652', 0.68], ['#302D7357', 0.89], ['#62E8FFF3', 1]
      ]
    };
  }

  static dropWarn(): LinearGradientOptions {
    return {
      angle: 155,
      colors: [
        ['#8AFFF9EC', 0], ['#40FFFFFF', 0.2], ['#08FFFFFF', 0.48],
        ['#1CA86736', 0.68], ['#30B96F3E', 0.89], ['#66FFF0D2', 1]
      ]
    };
  }

  static dropDanger(): LinearGradientOptions {
    return {
      angle: 155,
      colors: [
        ['#8AFFF3F0', 0], ['#40FFFFFF', 0.2], ['#08FFFFFF', 0.48],
        ['#1C9B3B34', 0.68], ['#32AD423A', 0.89], ['#66FFE4DF', 1]
      ]
    };
  }

  static dropInactive(): LinearGradientOptions {
    return { angle: 155, colors: [['#00FFFFFF', 0], ['#00FFFFFF', 1]] };
  }

  static dropCard(): LinearGradientOptions {
    return {
      angle: 155,
      colors: [
        ['#70FFFFFF', 0], ['#38FFFFFF', 0.19], ['#08FFFFFF', 0.5],
        ['#0BA89486', 0.72], ['#1FA89486', 0.92], ['#48FFFFFF', 1]
      ]
    };
  }

  static dropCardSoft(): LinearGradientOptions {
    return {
      angle: 155,
      colors: [
        ['#60FFFFFF', 0], ['#30FFFFFF', 0.2], ['#06FFFFFF', 0.52],
        ['#0DA89486', 0.74], ['#1DA89486', 0.92], ['#3DFFFFFF', 1]
      ]
    };
  }

  static dropField(): LinearGradientOptions {
    return {
      angle: 155,
      colors: [
        ['#78FFFFFF', 0], ['#3DFFFFFF', 0.21], ['#08FFFFFF', 0.5],
        ['#10A89486', 0.72], ['#24A89486', 0.91], ['#52FFFFFF', 1]
      ]
    };
  }

  static dropWell(): LinearGradientOptions {
    return {
      angle: 155,
      colors: [
        ['#4DFFFFFF', 0], ['#26FFFFFF', 0.2], ['#04FFFFFF', 0.5],
        ['#10A89486', 0.74], ['#21A89486', 0.92], ['#38FFFFFF', 1]
      ]
    };
  }

  static dropDialog(): LinearGradientOptions {
    return {
      angle: 155,
      colors: [
        ['#665B5556', 0], ['#294E4849', 0.18], ['#08000000', 0.46],
        ['#26000000', 0.72], ['#3D000000', 0.91], ['#334E4747', 1]
      ]
    };
  }
}

export class AppText {
  static readonly DISCLAIMER: string =
    '本应用只帮您核对和提醒，不诊断、不推荐处方药。用药有疑问，请咨询医生或药师。';
  static readonly DEMO_DATA_NOTE: string =
    '演示版内置的是简化说明书数据，仅用于展示核对流程，不能替代药品说明书和医嘱。';
}
