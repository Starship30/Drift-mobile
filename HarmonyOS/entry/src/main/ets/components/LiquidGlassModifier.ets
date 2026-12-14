/**
 * 鸿蒙原生真·液态玻璃（Liquid Glass）通用属性修饰器
 * 严格遵循 ArkTS 静态类型规范，联动全局“液态玻璃效果”开关
 */

export enum LiquidGlassVariant {
  CAPSULE = 'capsule',
  BUTTON = 'button',
  SHEET = 'sheet'
}

export class LiquidGlassModifier implements AttributeModifier<CommonAttribute> {
  private enabled: boolean;
  private variant: LiquidGlassVariant;
  private radiusVp: number;

  constructor(
    enabled: boolean = true,
    variant: LiquidGlassVariant = LiquidGlassVariant.CAPSULE,
    radiusVp: number = 999
  ) {
    this.enabled = enabled;
    this.variant = variant;
    this.radiusVp = radiusVp;
  }

  applyNormalAttribute(instance: CommonAttribute): void {
    instance.borderRadius(this.radiusVp);

    if (this.enabled) {
      const blurRadius: number = this.variant === LiquidGlassVariant.BUTTON ? 22 : 28;
      const fillRes: Resource = this.variant === LiquidGlassVariant.BUTTON
        ? $r('app.color.drift_liquid_btn_fill')
        : $r('app.color.drift_liquid_glass_fill');

      const effect: BackgroundEffectOptions = {
        radius: blurRadius,
        saturation: 1.4,
        brightness: 1.06,
        color: fillRes
      };

      // 先清零默认背景色（避免 Button 自带底色盖住毛玻璃），再叠加高通透 backgroundEffect
      instance.backgroundColor(Color.Transparent);
      instance.backgroundEffect(effect);
      instance.border({
        width: this.variant === LiquidGlassVariant.BUTTON ? 0.8 : 1,
        color: $r('app.color.drift_liquid_glass_border')
      });
      instance.shadow({
        radius: this.variant === LiquidGlassVariant.BUTTON ? 12 : 24,
        color: $r('app.color.drift_liquid_glass_shadow'),
        offsetX: 0,
        offsetY: this.variant === LiquidGlassVariant.BUTTON ? 4 : 8
      });
    } else {
      instance.backgroundColor($r('app.color.drift_liquid_glass_fallback'));
      instance.border({
        width: 0.8,
        color: $r('app.color.drift_glass_border')
      });
      instance.shadow({
        radius: this.variant === LiquidGlassVariant.BUTTON ? 8 : 16,
        color: $r('app.color.drift_liquid_glass_shadow'),
        offsetX: 0,
        offsetY: this.variant === LiquidGlassVariant.BUTTON ? 3 : 6
      });
    }
  }
}
