# ADR 0003：Developer ID 直发 + 公证，不上 Mac App Store

- 状态：已接受
- 日期：2026-12-13
- 关联：ADR 0002、test-matrix.md

## 背景

App 需要调用 `CTFontManagerRegisterFontsForURL` 做 session 级注册，并常驻菜单栏、注册登录项。App Sandbox 对系统级字体注册的限制尚未实测；MAS 还要求沙盒与审核。

## 选项

| 方案 | 可行性 | 代价 |
|---|---|---|
| **Developer ID + 公证** | 高，系统级 API 无沙盒限制 | 需 Apple Developer Program（$99/年）；手动下载分发 |
| Mac App Store | 低，沙盒可能拦 session 注册 | 审核、沙盒、无法自带更新机制 |
| ad-hoc 签名自用 | 可先跑通 | 每台机器要手动放行；无法分发 |

## 决定

**Developer ID Application 签名 + Hardened Runtime + 公证（notarytool），DMG/ZIP 直发；不做 MAS。**

- 更新：Sparkle 2 + EdDSA 签名。
- 本地开发：ad-hoc 签名先跑；公证在 P4 做。
- 不上 MAS；不接 IAP。

## 理由

1. session 注册属于系统级能力，沙盒下行为不确定，直发最稳。
2. 菜单栏常驻 + 登录项 + 自动更新，MAS 路径限制多。
3. 直发可以控制发布节奏，不需要审核等待。

## 代价

- 需要开发者账号与证书管理；首启 Gatekeeper 提示。
- 没有 MAS 的曝光与支付；对个人工具可接受。
- 公证失败会阻塞发布，需要提前在 P0/P1 验证签名链路。

## 验证

1. `codesign --verify --deep --strict` 通过。
2. `spctl -a -vv` 显示 `Notarized Developer ID`。
3. 干净机器（或新建用户）首次启动无“已损坏”提示。
4. 公证后的 App 仍能注册/注销 session 字体（关键回归项）。
5. Sparkle 更新后 journal 对账正常。
