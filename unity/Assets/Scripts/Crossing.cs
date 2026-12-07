using System;

namespace Vijaykshetra
{
    public sealed class Crossing
    {
        public const int TicksPerSecond = 30;
        public const int WaterSeconds = 55;
        private const int CollapseTick = 3 * TicksPerSecond + TicksPerSecond / 2;
        private const int Bank = 11800;
        private const int EastBank = 22200;
        private const int Gate = 34000;
        private const int FordOffset = 9000;
        private int repairTicks;
        private int unloadTicks;

        public int Ticks { get; private set; }
        public int Timber { get; private set; } = 2;
        public int X { get; private set; }
        public int Z { get; private set; }
        public bool Ford { get; private set; }
        public bool BridgeOpen { get; private set; } = true;
        public bool Started { get; private set; }
        public bool Won { get; private set; }
        public bool Lost { get; private set; }
        public bool Repairing => repairTicks > 0;
        public bool Finished => Won || Lost;

        public void Dispatch() => Started = true;

        public void SelectFord(bool ford)
        {
            if (!Finished && X <= Bank) Ford = ford;
        }

        public void Repair()
        {
            if (!Started || Finished || BridgeOpen || Repairing || Timber < 2) return;
            Timber -= 2;
            repairTicks = 210;
        }

        public void Tick()
        {
            if (!Started || Finished) return;
            Ticks++;
            if (Ticks == CollapseTick) BridgeOpen = false;
            if (Repairing && --repairTicks == 0) BridgeOpen = true;
            if (Ticks >= WaterSeconds * TicksPerSecond)
            {
                Lost = true;
                return;
            }

            if (X < Bank) X = Math.Min(Bank, X + 82);
            else if (X == Bank && Z != (Ford ? FordOffset : 0))
                Z = Approach(Z, Ford ? FordOffset : 0, 82);
            else if (X < EastBank)
            {
                if (Ford || BridgeOpen) X = Math.Min(EastBank, X + (Ford ? 55 : 82));
            }
            else if (Z > 0) Z = Approach(Z, 0, 82);
            else if (X < Gate) X = Math.Min(Gate, X + 82);
            else Won = ++unloadTicks >= 3 * TicksPerSecond;
        }

        private static int Approach(int current, int target, int speed)
        {
            return current < target ? Math.Min(target, current + speed) : Math.Max(target, current - speed);
        }
    }
}
