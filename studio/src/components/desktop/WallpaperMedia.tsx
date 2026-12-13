import { useEffect, useRef, useState } from "react";
import { fileUrl } from "../../lib/bridge";
import { cx } from "../../lib/utils";
import { Icon } from "../ui/Icon";
import type { WallpaperItem } from "../../lib/types";

export function WallpaperMedia({
  wallpaper,
  className,
  video = false,
  muted = true,
  controls = false,
  alt,
}: {
  wallpaper: WallpaperItem;
  className?: string;
  video?: boolean;
  muted?: boolean;
  controls?: boolean;
  alt?: string;
}) {
  const [failed, setFailed] = useState(false);
  const ref = useRef<HTMLVideoElement>(null);
  const thumb = fileUrl(wallpaper.thumb);
  const source = fileUrl(wallpaper.source);
  const playable = video && wallpaper.kind === "video" && wallpaper.status === "ready" && source && !failed;

  useEffect(() => {
    setFailed(false);
  }, [wallpaper.id]);

  useEffect(() => {
    if (!playable) return;
    ref.current?.play().catch(() => undefined);
  }, [playable]);

  if (playable) {
    return (
      <video
        ref={ref}
        src={source}
        poster={thumb}
        muted={muted}
        loop
        playsInline
        controls={controls}
        autoPlay
        onError={() => setFailed(true)}
        className={cx("h-full w-full object-cover", className)}
      />
    );
  }

  if (thumb) {
    return <img src={thumb} alt={alt ?? wallpaper.title} className={cx("h-full w-full object-cover", className)} draggable={false} />;
  }

  return (
    <div className={cx("flex h-full w-full items-center justify-center bg-surface-high", className)}>
      <div className="flex flex-col items-center gap-1 text-outline">
        <Icon name={wallpaper.kind === "video" ? "movie" : "image"} size={22} />
        <span className="font-mono text-[9px] uppercase tracking-[0.1em]">{wallpaper.status.replace("_", " ")}</span>
      </div>
    </div>
  );
}
