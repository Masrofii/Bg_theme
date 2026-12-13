import { isTauri, startResizeDrag, type ResizeEdge } from "../../lib/bridge";

const edges: { direction: ResizeEdge; className: string }[] = [
  { direction: "North", className: "left-2 right-2 top-0 h-[4px] cursor-ns-resize" },
  { direction: "South", className: "bottom-0 left-2 right-2 h-[4px] cursor-ns-resize" },
  { direction: "West", className: "bottom-2 left-0 top-2 w-[4px] cursor-ew-resize" },
  { direction: "East", className: "bottom-2 right-0 top-2 w-[4px] cursor-ew-resize" },
  { direction: "NorthWest", className: "left-0 top-0 h-3 w-3 cursor-nwse-resize" },
  { direction: "NorthEast", className: "right-0 top-0 h-3 w-3 cursor-nesw-resize" },
  { direction: "SouthWest", className: "bottom-0 left-0 h-3 w-3 cursor-nesw-resize" },
  { direction: "SouthEast", className: "bottom-0 right-0 h-3 w-3 cursor-nwse-resize" },
];

/**
 * The desktop shell hides native decorations, so the edges need explicit
 * hit targets. They only exist inside the Tauri webview.
 */
export function WindowResizeEdges() {
  if (!isTauri) return null;
  return (
    <div aria-hidden="true" className="pointer-events-none fixed inset-0 z-[46]">
      {edges.map((edge) => (
        <div
          key={edge.direction}
          onPointerDown={(event) => {
            if (event.button !== 0) return;
            event.preventDefault();
            void startResizeDrag(edge.direction);
          }}
          className={`pointer-events-auto absolute ${edge.className}`}
        />
      ))}
    </div>
  );
}
