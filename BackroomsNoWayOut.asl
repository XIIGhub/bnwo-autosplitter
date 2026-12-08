/* BNWO Autosplitter By XII */

state("BackroomsNoWayOut-Win64-Shipping")
{
}

startup
{
	refreshRate = 60;
	settings.Add("resetOnMenu", true, "Reset on main menu");

	vars.calibrated = false;
	vars.poolBase = 0L;
	vars.holders = new System.Collections.Generic.List<long>();
	vars.map = "";
	vars.prevMap = "";
	vars.world = 0UL;
	vars.prevWorld = 0UL;
	vars.lastTry = 0;
	vars.attempts = 0;
	vars.lastSeen = 0;
	vars.lastRecal = 0;
	vars.sawLevel = false;
	vars.level = 0UL;
	vars.level8Split = false;
	vars.level37Split = false;
	vars.level37Pawn = 0UL;
	vars.level37Try = 0;
	vars.exitActor = 0UL;
	vars.exitTry = 0;
	vars.splitMap = "";
	vars.mapSplit = false;
	vars.wasRunning = false;

	/* Maps that start and split the timer. */
	vars.gameplay = new string[]
	{
		"LevelTutorial",
		"Level0", "Level1", "Level2", "Level3", "Level4",
		"Level5", "Level6", "Level7", "Level8",
		"Level37", "BoilerRoom"
	};

	/* Menus and loading maps, used for pause/reset. */
	vars.menus = new string[]
	{
		"MainMenuMap", "SelectLevelMap", "MultiplayerMap", "LoadingScreenLevel"
	};
}

init
{
	Func<long, ulong> ReadU64 = (a) =>
	{
		try { return memory.ReadValue<ulong>(new IntPtr(a)); } catch { return 0UL; }
	};
	Func<long, uint> ReadU32 = (a) =>
	{
		try { return memory.ReadValue<uint>(new IntPtr(a)); } catch { return 0U; }
	};
	Func<long, ushort> ReadU16 = (a) =>
	{
		try { return memory.ReadValue<ushort>(new IntPtr(a)); } catch { return (ushort)0; }
	};
	Func<long, int, byte[]> ReadBytes = (a, n) =>
	{
		try { return memory.ReadBytes(new IntPtr(a), n); } catch { return new byte[0]; }
	};
	vars.ReadU64 = ReadU64;
	vars.ReadU32 = ReadU32;
	vars.ReadU16 = ReadU16;
	vars.ReadBytes = ReadBytes;

	Func<string, bool> IsGameplay = (name) =>
	{
		if (String.IsNullOrEmpty(name)) return false;
		foreach (var g in vars.gameplay) { if (g == name) return true; }
		return false;
	};
	Func<string, bool> IsKnown = (name) =>
	{
		if (String.IsNullOrEmpty(name)) return false;
		if (vars.IsGameplay(name)) return true;
		foreach (var m in vars.menus) { if (m == name) return true; }
		return false;
	};
	vars.IsGameplay = IsGameplay;
	vars.IsKnown = IsKnown;

	/* Decode a UE5 shipping FName from its two-byte header and string. */
	Func<ulong, string> Decode = (fname) =>
	{
		if (fname == 0UL) return "";
		uint idx = (uint)(fname & 0xFFFFFFFFUL);
		uint num = (uint)(fname >> 32);
		int block = (int)(idx >> 16);
		int off = (int)(idx & 0xFFFF);
		ulong blockPtr = vars.ReadU64((long)vars.poolBase + 0x10 + block * 8);
		if (blockPtr == 0UL) return "";
		long entry = (long)blockPtr + off * 2;
		ushort hdr = vars.ReadU16(entry);
		bool wide = (hdr & 1) != 0;
		int len = hdr >> 6;
		if (len <= 0 || len > 1023) len = hdr >> 1;
		if (len <= 0 || len > 1023) return "";
		byte[] b = vars.ReadBytes(entry + 2, wide ? len * 2 : len);
		if (b == null || b.Length == 0) return "";
		string s = wide ? Encoding.Unicode.GetString(b) : Encoding.UTF8.GetString(b);
		if (num > 0) s = s + "_" + num;
		return s;
	};
	vars.Decode = Decode;

	/* Current map name, preferring a playable world over a stale menu one. */
	Func<string> ReadMap = () =>
	{
		vars.world = 0UL;
		string fallback = "";
		ulong fallbackWorld = 0UL;
		var holders = (System.Collections.Generic.List<long>)vars.holders;
		foreach (var h in holders)
		{
			ulong w = vars.ReadU64((long)h);
			if (w < 0x10000UL || w > 0x7FFFFFFFFFFFUL) continue;
			string n = vars.Decode(vars.ReadU64((long)w + 0x18));
			if (vars.IsGameplay(n))
			{
				vars.world = w;
				return n;
			}
			if (fallback == "" && vars.IsKnown(n))
			{
				fallback = n;
				fallbackWorld = w;
			}
		}
		if (fallback != "") vars.world = fallbackWorld;
		return fallback;
	};
	vars.ReadMap = ReadMap;

	Func<ulong, string> ClassOf = (o) =>
	{
		if (o < 0x10000UL || o > 0x7FFFFFFFFFFFUL) return "";
		ulong cls = vars.ReadU64((long)o + 0x10);
		if (cls < 0x10000UL || cls > 0x7FFFFFFFFFFFUL) return "";
		return vars.Decode(vars.ReadU64((long)cls + 0x18));
	};
	vars.ClassOf = ClassOf;

	Func<ulong> FindLevel = () =>
	{
		if (vars.world == 0UL) return 0UL;
		for (int off = 0; off <= 0x800; off += 8)
		{
			ulong p = vars.ReadU64((long)vars.world + off);
			if (p < 0x10000UL || p > 0x7FFFFFFFFFFFUL) continue;
			if (vars.ClassOf(p) == "Level") return p;
		}
		return 0UL;
	};
	vars.FindLevel = FindLevel;

	/* The Level 8 exit actor owns the replicated co-op exit counters. */
	Func<ulong, ulong> FindExit = (level) =>
	{
		if (level == 0UL) return 0UL;
		ulong actors = vars.ReadU64((long)level + 0xA0);
		uint count = vars.ReadU32((long)level + 0xA8);
		if (actors == 0UL || count == 0U || count > 200000U) return 0UL;
		for (uint i = 0; i < count; i++)
		{
			ulong a = vars.ReadU64((long)actors + i * 8);
			if (a < 0x10000UL || a > 0x7FFFFFFFFFFFUL) continue;
			if (vars.ClassOf(a) == "LevelExit_BP_C") return a;
		}
		return 0UL;
	};
	vars.FindExit = FindExit;

	/* The controlling player's first-person pawn. Prefer the controller with a
	   local ULocalPlayer, then fall back to the first controller that owns a
	   pawn. Level 37 only starts its cutscene once every player has arrived, so
	   any one player's pawn reports the cutscene at the same moment. */
	Func<ulong, ulong> FindLocalPawn = (level) =>
	{
		if (level == 0UL) return 0UL;
		ulong actors = vars.ReadU64((long)level + 0xA0);
		uint count = vars.ReadU32((long)level + 0xA8);
		if (actors == 0UL || count == 0U || count > 200000U) return 0UL;
		ulong fallbackPawn = 0UL;
		for (uint i = 0; i < count; i++)
		{
			ulong a = vars.ReadU64((long)actors + i * 8);
			if (a < 0x10000UL || a > 0x7FFFFFFFFFFFUL) continue;
			if (vars.ClassOf(a) != "BP_PlayerController_C") continue;
			ulong pawn = vars.ReadU64((long)a + 0x2E8);
			if (vars.ClassOf(pawn) != "firstpersonmovement_C")
				pawn = vars.ReadU64((long)a + 0x350);
			if (vars.ClassOf(pawn) != "firstpersonmovement_C") continue;
			if (vars.ReadU64((long)a + 0x348) != 0UL) return pawn;
			if (fallbackPawn == 0UL) fallbackPawn = pawn;
		}
		return fallbackPawn;
	};
	vars.FindLocalPawn = FindLocalPawn;

	vars.calibrated = false;
	vars.attempts = 0;
	vars.lastTry = 0;
	vars.map = "";
	vars.prevMap = "";
	vars.world = 0UL;
	vars.prevWorld = 0UL;
	vars.sawLevel = false;
	vars.level = 0UL;
	vars.level8Split = false;
	vars.exitActor = 0UL;
	vars.exitTry = 0;
	vars.level37Split = false;
	vars.level37Pawn = 0UL;
	vars.level37Try = 0;
	vars.splitMap = "";
	vars.mapSplit = false;
	vars.wasRunning = false;
}

update
{
	if (!vars.calibrated)
	{
		if (Environment.TickCount - (int)vars.lastTry < 2000) return false;
		vars.lastTry = Environment.TickCount;
		vars.attempts = (int)vars.attempts + 1;

		var module = modules.FirstOrDefault(x => x.FileName != null && x.FileName.EndsWith(".exe", StringComparison.OrdinalIgnoreCase));
		if (module == null) return false;
		long imageBase = (long)module.BaseAddress;
		byte[] header = vars.ReadBytes(imageBase, 0x2000);
		if (header == null || header.Length < 0x400) return false;

		int pe = BitConverter.ToInt32(header, 0x3C);
		if (pe <= 0 || pe + 0x108 > header.Length) return false;
		int nsec = BitConverter.ToUInt16(header, pe + 6);
		int optSize = BitConverter.ToUInt16(header, pe + 20);
		int table = pe + 24 + optSize;
		if (nsec <= 0 || nsec > 96 || table + nsec * 40 > header.Length) return false;

		var secStart = new System.Collections.Generic.List<long>();
		var secSize = new System.Collections.Generic.List<int>();
		for (int i = 0; i < nsec; i++)
		{
			int o = table + i * 40;
			uint vsize = BitConverter.ToUInt32(header, o + 8);
			uint vaddr = BitConverter.ToUInt32(header, o + 12);
			uint chars = BitConverter.ToUInt32(header, o + 36);
			if ((chars & 0x80000000U) == 0U) continue;
			if (vsize < 8U) continue;
			secStart.Add(imageBase + (long)vaddr);
			secSize.Add((int)vsize);
		}
		if (secStart.Count == 0) return false;

		/* Find the FName pool: a block pointer whose first entry is "None". */
		long pool = 0L;
		for (int s = 0; s < secStart.Count && pool == 0L; s++)
		{
			byte[] buf = vars.ReadBytes(secStart[s], secSize[s]);
			if (buf == null || buf.Length < 0x18) continue;
			for (int i = 0; i + 8 <= buf.Length; i += 8)
			{
				ulong p = BitConverter.ToUInt64(buf, i);
				if (p < 0x10000UL || p > 0x7FFFFFFFFFFFUL) continue;
				if ((p & 3UL) != 0UL) continue;
				ulong w = vars.ReadU64((long)p);
				if (w == 0UL) continue;
				ushort hdr = (ushort)(w & 0xFFFFUL);
				uint chars = (uint)((w >> 16) & 0xFFFFFFFFUL);
				if (chars != 0x656E6F4EUL) continue;
				int l6 = hdr >> 6;
				int l1 = hdr >> 1;
				if (l6 != 4 && l1 != 4) continue;
				long cand = secStart[s] + i - 0x10;
				if (vars.ReadU32(cand + 8) > 64U) continue;
				if (vars.ReadU64(cand + 0x10) != p) continue;
				pool = cand;
				break;
			}
		}
		if (pool == 0L)
		{
			if ((int)vars.attempts <= 1) print("[BNWO] name pool not found yet");
			return false;
		}
		vars.poolBase = pool;

		/* Resolve the FName indices of the map names. */
		var names = new System.Collections.Generic.List<string>();
		foreach (var g in vars.gameplay) names.Add(g);
		foreach (var m in vars.menus) names.Add(m);

		var found = new System.Collections.Generic.Dictionary<uint, string>();
		uint curBlock = vars.ReadU32(pool + 8);
		int blocks = (int)curBlock + 1;
		if (blocks < 1) blocks = 1;
		if (blocks > 128) blocks = 128;
		for (int b = 0; b < blocks; b++)
		{
			ulong bp = vars.ReadU64(pool + 0x10 + b * 8);
			if (bp == 0UL) continue;
			byte[] blk = vars.ReadBytes((long)bp, 0x20000);
			if (blk == null || blk.Length < 0x100) continue;
			foreach (var name in names)
			{
				byte[] nb = Encoding.ASCII.GetBytes(name);
				for (int pos = 0; pos + 2 + nb.Length <= blk.Length; pos += 2)
				{
					ushort h = BitConverter.ToUInt16(blk, pos);
					int l = h >> 6;
					if (l != nb.Length)
					{
						l = h >> 1;
						if (l != nb.Length) continue;
					}
					bool ok = true;
					for (int k = 0; k < nb.Length; k++)
					{
						if (blk[pos + 2 + k] != nb[k]) { ok = false; break; }
					}
					if (!ok) continue;
					uint idx = (uint)((b << 16) | (pos / 2));
					if (!found.ContainsKey(idx)) found[idx] = name;
					break;
				}
			}
		}
		if (found.Count == 0)
		{
			print("[BNWO] map names not found in name pool");
			return false;
		}

		/* Find .data slots holding a live UWorld named after a known map. */
		var holders = new System.Collections.Generic.List<long>();
		for (int s = 0; s < secStart.Count && holders.Count < 64; s++)
		{
			byte[] buf = vars.ReadBytes(secStart[s], secSize[s]);
			if (buf == null || buf.Length < 0x28) continue;
			for (int i = 0; i + 8 <= buf.Length; i += 8)
			{
				ulong p = BitConverter.ToUInt64(buf, i);
				if (p < 0x10000UL || p > 0x7FFFFFFFFFFFUL) continue;
				if ((p & 7UL) != 0UL) continue;
				uint idx = (uint)(vars.ReadU64((long)p + 0x18) & 0xFFFFFFFFUL);
				if (!found.ContainsKey(idx)) continue;
				ulong cls = vars.ReadU64((long)p + 0x10);
				if (cls < 0x10000UL || cls > 0x7FFFFFFFFFFFUL) continue;
				string cname = vars.Decode(vars.ReadU64((long)cls + 0x18));
				if (cname != "World") continue;
				holders.Add(secStart[s] + i);
			}
		}

		vars.holders = holders;
		vars.calibrated = holders.Count > 0;
		if (holders.Count == 0)
		{
			print("[BNWO] no live world found yet");
			return false;
		}
		print("[BNWO] calibrated: pool=0x" + pool.ToString("X") + " world-slots=" + holders.Count);
	}

	vars.prevMap = vars.map;
	vars.prevWorld = vars.world;
	string map = vars.ReadMap();
	vars.map = map;

	/* Sticky: a playable level has been entered since the last menu reset. */
	if (vars.IsGameplay(vars.map)) vars.sawLevel = true;

	if (vars.map != vars.prevMap)
	{
		print("[BNWO] map " + vars.prevMap + " -> " + vars.map);
	}

	/* Level 8 ends when every living player is in the exit. */
	if (vars.map == "Level8")
	{
		if (vars.prevMap != "Level8" || vars.prevWorld != vars.world)
		{
			vars.level8Split = false;
			vars.level = 0UL;
			vars.exitActor = 0UL;
			vars.exitTry = 0;
		}

		/* Search once per second only until the exit actor is found; the world
		   change above already invalidates it on a reload. */
		if (vars.exitActor == 0UL && Environment.TickCount - (int)vars.exitTry >= 1000)
		{
			vars.exitTry = Environment.TickCount;
			if (vars.level == 0UL) vars.level = vars.FindLevel();
			vars.exitActor = vars.FindExit(vars.level);
		}
	}
	else if (vars.map == "Level37")
	{
		if (vars.prevMap != "Level37" || vars.prevWorld != vars.world)
		{
			vars.level37Split = false;
			vars.level = 0UL;
			vars.level37Pawn = 0UL;
			vars.level37Try = 0;
		}

		if (Environment.TickCount - (int)vars.level37Try >= 1000)
		{
			vars.level37Try = Environment.TickCount;
			/* A respawn frees the old pawn: drop the stale pointer first. */
			if (vars.level37Pawn != 0UL && vars.ClassOf(vars.level37Pawn) != "firstpersonmovement_C")
				vars.level37Pawn = 0UL;
			if (vars.level37Pawn == 0UL)
			{
				if (vars.level == 0UL) vars.level = vars.FindLevel();
				vars.level37Pawn = vars.FindLocalPawn(vars.level);
			}
		}
	}
	else if (vars.IsGameplay(vars.map))
	{
		vars.level = 0UL;
		vars.exitActor = 0UL;
		vars.exitTry = 0;
		vars.level37Pawn = 0UL;
		vars.level37Try = 0;
	}

	/* Split on entering a new playable level. Empty and loading worlds are
	   ignored, so a death reload cannot add a split. */
	bool running = timer.CurrentPhase == TimerPhase.Running;
	if (running && !vars.wasRunning)
	{
		vars.splitMap = vars.IsGameplay(vars.map) ? vars.map : "";
		vars.mapSplit = false;
	}
	if (running)
	{
		if (vars.IsGameplay(vars.map))
		{
			if (vars.splitMap == "")
			{
				vars.splitMap = vars.map;
			}
			else if (vars.splitMap != vars.map)
			{
				vars.splitMap = vars.map;
				/* Level 37's cutscene-start split is handled below. */
				if (vars.map != "Level37") vars.mapSplit = true;
				else vars.mapSplit = false;
			}
		}
	}
	else
	{
		vars.splitMap = "";
		vars.mapSplit = false;
	}
	vars.wasRunning = running;

	/* Rediscover the world slots if the client loses them across a travel. */
	if (vars.map != "")
	{
		vars.lastSeen = Environment.TickCount;
	}
	else if (vars.calibrated
		&& Environment.TickCount - (int)vars.lastSeen > 4000
		&& Environment.TickCount - (int)vars.lastRecal > 4000)
	{
		vars.lastRecal = Environment.TickCount;
		vars.calibrated = false;
		vars.lastTry = 0;
		vars.attempts = 0;
		print("[BNWO] world not readable, recalibrating");
	}
}

start
{
	vars.level8Split = false;
	vars.exitActor = 0UL;
	vars.exitTry = 0;
	vars.level37Split = false;
	vars.level37Pawn = 0UL;
	vars.level37Try = 0;
	vars.mapSplit = false;
	vars.splitMap = vars.IsGameplay(vars.map) ? vars.map : "";
	if (vars.world == 0UL) return false;
	if (!vars.IsGameplay(vars.map)) return false;
	if (vars.prevWorld == vars.world && vars.prevMap == vars.map) return false;
	return true;
}

split
{
	/* Level 8: split when every living player is inside the exit. Only consume
	   the flag while the timer is running, so a paused tick cannot eat it. */
	if (!vars.level8Split && vars.map == "Level8" && vars.exitActor != 0UL
		&& timer.CurrentPhase == TimerPhase.Running)
	{
		int inExit = (int)vars.ReadU32((long)vars.exitActor + 0x2C0);
		int living = (int)vars.ReadU32((long)vars.exitActor + 0x2C4);
		if (living > 0 && inExit > 0 && inExit >= living)
		{
			vars.level8Split = true;
			vars.mapSplit = false;
			print("[BNWO] level 8 ending (all players in exit)");
			return true;
		}
	}

	/* Level 37 cutscene start: the player pawn's cutscene pointer. */
	if (!vars.level37Split && vars.map == "Level37" && vars.level37Pawn != 0UL
		&& timer.CurrentPhase == TimerPhase.Running)
	{
		if (vars.ReadU64((long)vars.level37Pawn + 0xAC0) != 0UL)
		{
			vars.level37Split = true;
			vars.mapSplit = false;
			print("[BNWO] level 37 cutscene start");
			return true;
		}
	}

	/* Map split; Level 37 uses the cutscene-start signal instead. */
	if (vars.mapSplit && vars.map != "Level37")
	{
		vars.mapSplit = false;
		return true;
	}

	return false;
}

isLoading
{
	return !vars.IsGameplay(vars.map);
}

reset
{
	if (!settings["resetOnMenu"]) return false;
	if (!vars.sawLevel) return false;
	if (vars.map != "MainMenuMap" && vars.map != "SelectLevelMap") return false;
	if (timer.CurrentPhase != TimerPhase.Running && timer.CurrentPhase != TimerPhase.Paused) return false;
	vars.sawLevel = false;
	vars.splitMap = "";
	vars.mapSplit = false;
	return true;
}
