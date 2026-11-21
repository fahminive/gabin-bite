import { Link, usePage } from '@inertiajs/react';
import { LayoutDashboard, ClipboardList, CookingPot, UserRound, LayoutGrid } from 'lucide-react';
import { cn } from '@/lib/utils';
import { dashboard } from '@/routes';
import * as sales from '@/actions/App/Http/Controllers/PenjualanController';
import * as productions from '@/actions/App/Http/Controllers/ProduksiController';
import { edit } from '@/routes/profile';
import { MobileMenuSheet } from '@/components/mobile-menu-sheet';

type NavEntry = {
    title: string;
    // eslint-disable-next-line @typescript-eslint/no-explicit-any
    href: any;
    icon: typeof LayoutDashboard;
    active: boolean;
};

export function MobileBottomNav() {
    const { url } = usePage();

    const isCurrent = (path: string) => {
        if (path === '/dashboard') {
            return url === '/dashboard' || url === '/';
        }
        if (path === '/settings') {
            return url.startsWith('/settings');
        }
        return url.startsWith(path);
    };

    const items: Array<NavEntry | 'menu'> = [
        {
            title: 'Beranda',
            href: dashboard(),
            icon: LayoutDashboard,
            active: isCurrent('/dashboard'),
        },
        {
            title: 'PO Penjualan',
            href: sales.index().url,
            icon: ClipboardList,
            active: isCurrent('/sales'),
        },
        'menu',
        {
            title: 'Produksi',
            href: productions.index().url,
            icon: CookingPot,
            active: isCurrent('/productions'),
        },
        {
            title: 'Profil',
            href: edit(),
            icon: UserRound,
            active: isCurrent('/settings'),
        },
    ];

    return (
        <nav
            aria-label="Navigasi Bawah Smartphone"
            className="fixed bottom-0 left-0 right-0 z-40 block md:hidden print:hidden"
        >
            <div className="mx-2 mb-2 rounded-[26px] border border-white/40 bg-white/50 px-1 shadow-lg shadow-black/10 backdrop-blur-xl dark:border-white/10 dark:bg-neutral-900/50">
                <div className="flex items-end justify-around">
                    {items.map((item, i) =>
                        item === 'menu' ? (
                            <div key="menu" className="-mt-7 flex w-[64px] shrink-0 justify-center pb-1.5">
                                <MobileMenuSheet />
                            </div>
                        ) : (
                            <BottomNavItem key={item.title} item={item} />
                        ),
                    )}
                </div>
            </div>
        </nav>
    );
}

function BottomNavItem({ item }: { item: NavEntry }) {
    const Icon = item.icon;
    return (
        <Link
            href={item.href}
            prefetch
            className={cn(
                'relative flex w-[64px] flex-col items-center gap-0.5 py-2 transition-all duration-200 active:scale-95 touch-manipulation',
                item.active
                    ? 'text-primary font-bold'
                    : 'text-muted-foreground hover:text-foreground font-medium',
            )}
        >
            {item.active && <span className="absolute top-1 h-0.5 w-4 rounded-full bg-primary" />}
            <Icon className="h-5 w-5" strokeWidth={item.active ? 2.5 : 2} />
            <span className="text-[10px] leading-none tracking-tight">{item.title}</span>
        </Link>
    );
}
