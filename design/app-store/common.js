// Shared by every App Store art variant. render.py passes the canvas size and Apple's
// art safe area in the query string: ?w=&h=&sx=&sy=&sw=&sh=[&guide=1]

const Params = new URLSearchParams(location.search);
const W = +Params.get("w");
const H = +Params.get("h");
const Safe = { x: +Params.get("sx"), y: +Params.get("sy"), w: +Params.get("sw"), h: +Params.get("sh") };
const Canvas = document.getElementById("canvas");
Canvas.style.width = W + "px";
Canvas.style.height = H + "px";

const LufiSource = "../../app/images/LufiExcited.svg";
const LufiAspect = 676 / 1214;
const SpeakerSvg = '<svg viewBox="0 0 24 24"><path d="M11 5L6 9L2 9L2 15L6 15L11 19Z M15.54 8.46a5 5 0 0 1 0 7.07 M19.07 4.93a10 10 0 0 1 0 14.14"/></svg>';

// A layout grid of GridWidth x GridHeight units, scaled to fit the safe area and centred in it.
function FitGrid(GridWidth, GridHeight)
{
  const Scale = Math.min(Safe.w / GridWidth, Safe.h / GridHeight);
  const OriginX = Safe.x + (Safe.w - GridWidth * Scale) / 2;
  const OriginY = Safe.y + (Safe.h - GridHeight * Scale) / 2;
  return {
    Scale: Scale,
    X: Value => OriginX + Value * Scale,
    Y: Value => OriginY + Value * Scale,
    S: Value => Value * Scale,
  };
}

function AddElement(Tag, ClassName, Style, Parent)
{
  const Element = document.createElement(Tag);
  if (ClassName)
  {
    Element.className = ClassName;
  }
  Object.assign(Element.style, Style || {});
  (Parent || Canvas).appendChild(Element);
  return Element;
}

const Px = Value => Value + "px";

function ShowGuide()
{
  if (!Params.get("guide"))
  {
    return;
  }
  AddElement("div", "", {
    position: "absolute", boxSizing: "border-box", border: "6px dashed #FF2D55", zIndex: 100,
    left: Px(Safe.x), top: Px(Safe.y), width: Px(Safe.w), height: Px(Safe.h),
  });
}
