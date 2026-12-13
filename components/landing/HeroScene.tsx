'use client';

import { Canvas, useFrame, useThree } from '@react-three/fiber';
import { Float, Sparkles } from '@react-three/drei';
import { useEffect, useMemo, useRef, useState } from 'react';
import * as THREE from 'three';
import { useScrollTideProgress } from '@/components/motion/useScrollTide';

/** Hex langsung dari palet tailwind: three tidak membaca token Tailwind. */
const COLOR = {
  forest: '#9A6C00',
  deep: '#6E4C00',
  jungle: '#2B1F06',
  fern: '#D4A017',
  lime: '#F5D76E',
  amber: '#E0A526',
  bone: '#F4EFE0',
} as const;

type Vec3 = [number, number, number];

/** Daun pakis purba: batang pendek dan lima helai daun yang melebar ke atas. */
function Frond({
  position,
  rotation,
  scale = 1,
  tone,
  opacity,
}: {
  position: Vec3;
  rotation?: Vec3;
  scale?: number;
  tone: string;
  opacity: number;
}) {
  const blades = [-0.78, -0.42, 0, 0.42, 0.78];

  return (
    <group position={position} rotation={rotation ?? [0, 0, 0]} scale={scale}>
      <mesh position={[0, 0.36, 0]}>
        <cylinderGeometry args={[0.02, 0.05, 0.8, 5]} />
        <meshStandardMaterial color={COLOR.jungle} roughness={1} />
      </mesh>
      {blades.map((angle, i) => (
        <mesh
          key={i}
          position={[Math.sin(angle) * 0.52, 0.52 + Math.cos(angle) * 0.6, 0]}
          rotation={[0, 0, -angle]}
        >
          <planeGeometry args={[0.12, 1.45]} />
          <meshStandardMaterial
            color={tone}
            side={THREE.DoubleSide}
            transparent
            opacity={opacity}
            roughness={1}
            emissive={COLOR.deep}
            emissiveIntensity={0.12}
          />
        </mesh>
      ))}
    </group>
  );
}

/** Rusuk fosil: tulang punggung tegak dan iga melengkung dua sisi. */
function Ribcage() {
  const ribs = Array.from({ length: 7 }, (_, i) => i);

  return (
    <group position={[1.55, 0.15, 0.5]} rotation={[0, 0, -0.12]}>
      <mesh>
        <capsuleGeometry args={[0.075, 3.1, 5, 12]} />
        <meshStandardMaterial
          color={COLOR.bone}
          roughness={0.85}
          metalness={0.05}
          emissive={COLOR.fern}
          emissiveIntensity={0.05}
        />
      </mesh>

      {[1, -1].map((side) => (
        <group key={side} scale={[side, 1, 1]}>
          {ribs.map((i) => {
            const radius = 1.02 - Math.abs(i - 3) * 0.09;
            return (
              <mesh
                key={i}
                position={[0.02, -1.06 + i * 0.35, 0]}
                rotation={[0, 0, -0.16]}
                scale={[1, 0.72, 1]}
              >
                <torusGeometry args={[radius, 0.045, 6, 24, Math.PI * 0.78]} />
                <meshStandardMaterial
                  color={COLOR.bone}
                  side={THREE.DoubleSide}
                  roughness={0.9}
                  transparent
                  opacity={0.55 - Math.abs(i - 3) * 0.04}
                  emissive={COLOR.fern}
                  emissiveIntensity={0.03}
                />
              </mesh>
            );
          })}
        </group>
      ))}
    </group>
  );
}

/** Satu jejak kaki tiga jari di tanah hutan. */
function Footprint({
  position,
  rotation = 0,
  scale = 1,
  opacity = 0.4,
}: {
  position: Vec3;
  rotation?: number;
  scale?: number;
  opacity?: number;
}) {
  const material = (
    <meshStandardMaterial
      color={COLOR.lime}
      emissive={COLOR.fern}
      emissiveIntensity={0.35}
      transparent
      opacity={opacity}
      roughness={1}
      side={THREE.DoubleSide}
    />
  );

  return (
    <group position={position} rotation={[0, rotation, 0]} scale={scale}>
      <mesh rotation={[-Math.PI / 2, 0, 0]} position={[0, 0, 0]} scale={[1, 0.86, 1]}>
        <circleGeometry args={[0.24, 18]} />
        {material}
      </mesh>
      {[-0.36, 0, 0.36].map((spread) => (
        <group key={spread} position={[Math.sin(spread) * 0.38, 0, -Math.cos(spread) * 0.3]} rotation={[0, spread, 0]}>
          <mesh rotation={[-Math.PI / 2, 0, 0]} scale={[0.5, 1.5, 1]}>
            <circleGeometry args={[0.1, 10]} />
            {material}
          </mesh>
        </group>
      ))}
    </group>
  );
}

const FOOTPRINTS: Array<{ position: Vec3; rotation: number; scale: number; opacity: number }> = [
  { position: [-0.55, -1.53, 2.4], rotation: 0.16, scale: 1, opacity: 0.42 },
  { position: [0.5, -1.53, 1.35], rotation: -0.12, scale: 0.9, opacity: 0.36 },
  { position: [-0.4, -1.53, 0.25], rotation: 0.18, scale: 0.78, opacity: 0.3 },
  { position: [0.34, -1.53, -0.85], rotation: -0.1, scale: 0.66, opacity: 0.24 },
  { position: [-0.28, -1.53, -1.9], rotation: 0.2, scale: 0.54, opacity: 0.18 },
  { position: [0.22, -1.53, -2.9], rotation: -0.08, scale: 0.44, opacity: 0.13 },
];

function DistantFerns({ compact }: { compact: boolean }) {
  const count = compact ? 5 : 9;
  const fronds = useMemo(() => {
    let seed = 7;
    const random = () => {
      seed = (seed * 16807) % 2147483647;
      return (seed - 1) / 2147483646;
    };
    return Array.from({ length: count }, (_, i) => ({
      x: -6.4 + (12.8 / Math.max(1, count - 1)) * i + (random() - 0.5) * 0.8,
      z: -6.2 + random() * 1.6,
      scale: 1.15 + random() * 0.75,
      tone: i % 2 === 0 ? COLOR.deep : COLOR.forest,
    }));
  }, [count]);

  return (
    <group position={[0, -1.5, 0]}>
      {fronds.map((frond, i) => (
        <Frond
          key={i}
          position={[frond.x, 0, frond.z]}
          scale={frond.scale}
          tone={frond.tone}
          opacity={0.32}
        />
      ))}
    </group>
  );
}

function TrexWorld({ compact }: { compact: boolean }) {
  const scroll = useScrollTideProgress();
  const scene = useThree((state) => state.scene);
  const camera = useThree((state) => state.camera);
  const gl = useThree((state) => state.gl);

  const root = useRef<THREE.Group>(null);
  const back = useRef<THREE.Group>(null);
  const mid = useRef<THREE.Group>(null);
  const front = useRef<THREE.Group>(null);

  const eased = useRef(0);
  const pointer = useRef({ x: 0, y: 0 });

  useFrame((state, delta) => {
    const dt = Math.min(delta, 0.05);
    eased.current += (scroll.current - eased.current) * (1 - Math.exp(-dt * 6));
    pointer.current.x += (state.pointer.x - pointer.current.x) * (1 - Math.exp(-dt * 4));
    pointer.current.y += (state.pointer.y - pointer.current.y) * (1 - Math.exp(-dt * 4));

    const progress = eased.current;
    const { x: px, y: py } = pointer.current;

    // Kamera bergerak maju dan naik sedikit mengikuti scroll.
    camera.position.x = px * 0.5;
    camera.position.y = 0.55 - progress * 0.4 + py * 0.16;
    camera.position.z = 10.2 - progress * 2.7;
    camera.lookAt(0, -0.2 + progress * 0.35, 0);

    if (root.current) {
      root.current.rotation.y = px * 0.14 + progress * 0.24;
      root.current.rotation.x = py * -0.05;
    }
    if (back.current) {
      back.current.position.y = progress * 0.45;
      back.current.position.x = px * -0.55;
    }
    if (mid.current) {
      mid.current.position.y = -progress * 0.95;
      mid.current.rotation.z = px * 0.015;
    }
    if (front.current) {
      front.current.position.y = -progress * 2.1;
      front.current.position.x = px * 0.9;
    }
  });

  // Lepaskan geometry, material, dan konteks WebGL saat scene ditutup.
  useEffect(() => {
    return () => {
      scene.traverse((node) => {
        const mesh = node as THREE.Mesh;
        mesh.geometry?.dispose?.();
        const material = mesh.material as THREE.Material | THREE.Material[] | undefined;
        if (Array.isArray(material)) material.forEach((item) => item.dispose());
        else material?.dispose?.();
      });
      scene.clear();
      gl.dispose();
    };
  }, [scene, gl]);

  return (
    <>
      <fog attach="fog" args={[COLOR.jungle, 9, 24]} />

      <hemisphereLight args={[COLOR.fern, COLOR.jungle, 0.5]} />
      <directionalLight position={[4, 7, 5]} intensity={1.35} color={COLOR.bone} />
      <pointLight position={[3.2, 2.2, -5]} intensity={42} distance={24} decay={2} color={COLOR.amber} />
      <pointLight position={[-4, -1, 3]} intensity={16} distance={18} decay={2} color={COLOR.lime} />

      {/* Matahari amber di balik kabut. */}
      <mesh position={[3.1, 1.7, -9]}>
        <circleGeometry args={[1.7, 40]} />
        <meshBasicMaterial color={COLOR.amber} transparent opacity={0.14} />
      </mesh>
      <mesh position={[3.1, 1.7, -8.9]}>
        <circleGeometry args={[0.6, 32]} />
        <meshBasicMaterial color={COLOR.amber} transparent opacity={0.22} />
      </mesh>

      <group ref={root}>
        <group ref={back}>
          <DistantFerns compact={compact} />
        </group>

        <group ref={mid}>
          <Float speed={0.8} rotationIntensity={0.08} floatIntensity={0.3} floatingRange={[-0.05, 0.07]}>
            <Ribcage />
          </Float>

          <Frond position={[-2.5, -1.45, 1.2]} scale={1.5} tone={COLOR.deep} opacity={0.62} />
          <Frond position={[-2.05, -1.45, 2.1]} scale={1.05} tone={COLOR.forest} opacity={0.5} />
          <Frond position={[2.4, -1.45, 1.6]} scale={1.35} tone={COLOR.deep} opacity={0.58} />
          <Frond position={[2.85, -1.45, 0.6]} scale={1.7} tone={COLOR.forest} opacity={0.42} />
        </group>

        <group ref={front}>
          <Frond position={[-3.4, -1.9, 4]} scale={2.1} tone={COLOR.jungle} opacity={0.9} />
          <Frond position={[3.6, -1.95, 4.4]} scale={2.3} tone={COLOR.jungle} opacity={0.92} />
        </group>

        <mesh rotation={[-Math.PI / 2, 0, 0]} position={[0, -1.6, -2]}>
          <circleGeometry args={[14, 48]} />
          <meshStandardMaterial color={COLOR.jungle} roughness={1} />
        </mesh>

        {FOOTPRINTS.map((step, i) => (
          <Footprint key={i} {...step} />
        ))}
      </group>

      <Sparkles
        count={compact ? 26 : 68}
        scale={[10, 6, 8]}
        position={[0, 0.4, 0]}
        size={compact ? 2 : 2.6}
        speed={0.18}
        opacity={0.45}
        color={COLOR.amber}
        noise={0.35}
      />
    </>
  );
}

/**
 * Scene 3D dunia T-Rex. Dimuat dinamis dengan ssr:false; canvas hanya aktif
 * saat terlihat agar baterai dan GPU tidak dipakai di luar layar.
 */
export function HeroScene({ compact = false }: { compact?: boolean }) {
  const host = useRef<HTMLDivElement>(null);
  const [paused, setPaused] = useState(false);
  const [dpr, setDpr] = useState<[number, number]>([1, 2]);

  useEffect(() => {
    setDpr(compact ? [1, 1.5] : [1, 2]);
  }, [compact]);

  useEffect(() => {
    const node = host.current;
    if (!node || typeof IntersectionObserver === 'undefined') return;
    const observer = new IntersectionObserver(([entry]) => setPaused(!entry.isIntersecting), {
      rootMargin: '160px',
    });
    observer.observe(node);
    return () => observer.disconnect();
  }, []);

  return (
    <div ref={host} className="absolute inset-0">
      <Canvas
        dpr={dpr}
        camera={{ position: [0, 0.55, 10.2], fov: 42, near: 0.1, far: 60 }}
        gl={{
          antialias: !compact,
          alpha: true,
          powerPreference: 'high-performance',
          preserveDrawingBuffer: false,
        }}
        frameloop={paused ? 'never' : 'always'}
        onCreated={({ gl }) => gl.setClearAlpha(0)}
      >
        <TrexWorld compact={compact} />
      </Canvas>
    </div>
  );
}
