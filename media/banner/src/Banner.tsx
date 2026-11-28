import React from "react";
import { AbsoluteFill, Img, staticFile } from "remotion";

const ink = "#F4F4F5", muted = "#9A9AA3", lime = "#CBF26A", panel = "#141418", line = "#26262D";
const font = "-apple-system, 'SF Pro Display', 'Helvetica Neue', Inter, Arial, sans-serif";

const Row: React.FC<{ label: string; value: string; strike?: string; bold?: boolean }> = ({ label, value, strike, bold }) => (
  <div style={{ display: "flex", justifyContent: "space-between", fontSize: 19, padding: "7px 0", color: bold ? "#111" : "#3a3a40", fontWeight: bold ? 800 : 500 }}>
    <span>{label}</span>
    <span>{strike && <s style={{ color: "#999", marginRight: 8, fontWeight: 400 }}>{strike}</s>}{value}</span>
  </div>
);

const Basket: React.FC<{ icon: string; name: string; total: string; delivery: string; strike?: string; service: string; win?: boolean }> = (p) => (
  <div style={{ background: "#fff", borderRadius: 22, padding: "18px 20px", boxShadow: "0 10px 30px rgba(0,0,0,.35)", border: p.win ? `3px solid ${lime}` : "3px solid transparent" }}>
    <div style={{ display: "flex", alignItems: "center", gap: 12, marginBottom: 8 }}>
      <Img src={staticFile(p.icon)} style={{ width: 44, height: 44, borderRadius: 11 }} />
      <div style={{ fontSize: 24, fontWeight: 800, color: "#111" }}>{p.name}</div>
      {p.win && <div style={{ marginLeft: "auto", background: lime, color: "#111", fontWeight: 800, fontSize: 15, padding: "5px 10px", borderRadius: 999 }}>CHEAPER</div>}
    </div>
    <Row label="Classic Chicken Sandwich" value="£5.49" />
    <Row label="Delivery fee" value={p.delivery} strike={p.strike} />
    <Row label="Service fee" value={p.service} />
    <Row label="Small order fee" value="£6.51" />
    <div style={{ height: 1, background: "#eee", margin: "6px 0" }} />
    <Row label="Total" value={p.total} bold />
  </div>
);

const Phone: React.FC = () => (
  <div style={{ width: 430, height: 820, borderRadius: 64, background: "#000", padding: 14, boxShadow: "0 40px 100px rgba(0,0,0,.6), 0 0 0 2px #2a2a30" }}>
    <div style={{ width: "100%", height: "100%", borderRadius: 52, background: "linear-gradient(180deg,#0E7C6F 0%,#0b5d54 40%,#f2f2f5 40%)", position: "relative", overflow: "hidden", fontFamily: font }}>
      <div style={{ position: "absolute", top: 14, left: "50%", transform: "translateX(-50%)", width: 128, height: 36, borderRadius: 20, background: "#000", display: "flex", alignItems: "center", justifyContent: "space-between", padding: "0 14px" }}>
        <span style={{ fontSize: 16 }}>🚗</span><span style={{ color: "#3DDC84", fontSize: 14, fontWeight: 700 }}>2:41</span>
      </div>
      <div style={{ padding: "70px 22px 0", color: "#fff" }}>
        <div style={{ fontSize: 15, opacity: .8, fontWeight: 600 }}>Pop Thighs · 1× Classic Chicken Sandwich</div>
        <div style={{ fontSize: 30, fontWeight: 800, marginTop: 6 }}>Same order, two apps</div>
      </div>
      <div style={{ padding: "26px 18px", display: "flex", flexDirection: "column", gap: 16 }}>
        <Basket icon="MunchBox.png" name="Munch Box" total="£14.81" delivery="£0.99" strike="£1.99" service="£1.82" win />
        <Basket icon="Grubroo.png" name="Eat Me" total="£15.95" delivery="£2.79" service="£1.16" />
      </div>
    </div>
  </div>
);

const Step: React.FC<{ n: string; text: string; tint?: string }> = ({ n, text, tint }) => (
  <div style={{ display: "flex", alignItems: "center", gap: 14, fontSize: 24, color: ink }}>
    <div style={{ width: 34, height: 34, borderRadius: 10, background: tint || panel, border: `1px solid ${line}`, display: "grid", placeItems: "center", fontSize: 15, fontWeight: 800, color: tint ? "#111" : muted }}>{n}</div>
    <span>{text}</span>
  </div>
);

const pink = "#FF4FA3", teal = "#19D3C5";
const Blob: React.FC<{ x: number; y: number; r: number; c: string; o?: number }> = ({ x, y, r, c, o = 0.55 }) => (
  <div style={{ position: "absolute", left: x - r, top: y - r, width: r * 2, height: r * 2, borderRadius: "50%", background: c, opacity: o, filter: "blur(90px)" }} />
);
const Sticker: React.FC<{ f: string; x: number; y: number; w: number; rot?: number; z?: number }> = ({ f, x, y, w, rot = 0, z = 5 }) => (
  <Img src={staticFile(f)} style={{ position: "absolute", left: x, top: y, width: w, transform: `rotate(${rot}deg)`, zIndex: z, filter: "drop-shadow(0 24px 30px rgba(0,0,0,.55))" }} />
);

export const Banner: React.FC = () => (
  <AbsoluteFill style={{ background: "#0B0B0E", fontFamily: font, color: ink, overflow: "hidden" }}>
    <Blob x={1250} y={180} r={320} c={lime} o={0.35} />
    <Blob x={1500} y={760} r={300} c={pink} o={0.45} />
    <Blob x={150} y={880} r={300} c={teal} o={0.35} />
    <Blob x={820} y={80} r={220} c={pink} o={0.25} />
    <div style={{ position: "absolute", left: 100, top: 0, bottom: 0, width: 800, display: "flex", flexDirection: "column", justifyContent: "center" }}>
      <div style={{ display: "flex", alignItems: "center", gap: 16, marginBottom: 40 }}>
        <div style={{ width: 60, height: 60, borderRadius: 16, background: lime, color: "#111", fontWeight: 900, fontSize: 36, display: "grid", placeItems: "center" }}>T</div>
        <div style={{ fontSize: 40, fontWeight: 800, letterSpacing: -0.8 }}>Tomer</div>
        <div style={{ marginLeft: 12, fontSize: 18, color: muted, border: `1px solid ${line}`, borderRadius: 999, padding: "7px 14px" }}>Built on H</div>
      </div>
      <div style={{ fontSize: 100, fontWeight: 850, lineHeight: 1.0, letterSpacing: -3 }}>
        Your side of<br /><span style={{ background: `linear-gradient(90deg, ${lime}, ${teal} 55%, ${pink})`, WebkitBackgroundClip: "text", color: "transparent" }}>every app.</span>
      </div>
      <div style={{ fontSize: 30, color: muted, marginTop: 32, lineHeight: 1.38, maxWidth: 680 }}>
        It uses the apps on your phone for you: compares prices, chases refunds, books the cheaper ride, and <span style={{ color: lime }}>asks before anything is sent.</span>
      </div>
      <div style={{ display: "flex", gap: 14, marginTop: 56, alignItems: "center" }}>
        {["MunchBox.png", "Grubroo.png", "Ryde.png", "Pull.png", "FleeBay.png", "Lingbuy.png", "Spoonin.png", "GreeneKink.png"].map((f) => (
          <Img key={f} src={staticFile(f)} style={{ width: 58, height: 58, borderRadius: 15, boxShadow: "0 6px 16px rgba(0,0,0,.4)" }} />
        ))}
      </div>
      <div style={{ color: muted, fontSize: 18, marginTop: 14 }}>demo-safe parody apps</div>
    </div>
    <div style={{ position: "absolute", right: 120, top: 40, transform: "rotate(3deg)", zIndex: 2 }}><Phone /></div>
    <Sticker f="g_coins.png" x={1380} y={-10} w={230} rot={10} z={1} />
    <Sticker f="g_sandwich.png" x={830} y={20} w={215} rot={-12} />
    <Sticker f="g_taxi.png" x={560} y={712} w={230} rot={-6} />
    <Sticker f="g_phone.png" x={800} y={480} w={290} rot={-8} />
  </AbsoluteFill>
);
