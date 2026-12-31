import type { Metadata } from 'next';
import './globals.css';
export const metadata: Metadata = { title: '2027 Planner', description: 'Make every day count.' };
export default function Layout({children}: {children: React.ReactNode}) {
 return <html lang="en"><body>{children}</body></html>;
}
