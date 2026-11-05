/// The tier of a reward, ordered from lowest to highest.
enum RewardTier {
  // ── CORE REWARDS (existing - for Day/Week/Goal/Bucket/Diary) ──
  spark,
  flame,
  ember,
  blaze,
  crystal,
  prism,
  radiant,
  nova,

  // ── DASHBOARD REWARDS (new - 7 tiers) ──
  dashboardBronze, // Dashboard Tier 1
  dashboardSilver, // Dashboard Tier 2
  dashboardGold, // Dashboard Tier 3
  dashboardPlatinum, // Dashboard Tier 4
  dashboardDiamond, // Dashboard Tier 5
  dashboardOmega, // Dashboard Tier 6
  dashboardApex, // Dashboard Tier 7
  // ── GLOBAL RANK REWARDS (13 tiers total) ──
  rankElite, // Top 100
  rankMaster, // Top 50
  rankLegend, // Top 20
  rank10, // Rank 10
  rank9, // Rank 9
  rank8, // Rank 8
  rank7, // Rank 7
  rank6, // Rank 6
  rank5, // Rank 5
  rank4, // Rank 4
  rank3, // Rank 3
  rank2, // Rank 2
  rank1, // Rank 1
}

/// The colour variant of a reward.
enum RewardColor {
  // Core
  sparkBlue,
  flameSilver,
  emberGreen,
  blazeOrange,
  crystalDeepBlue,
  prismWhite,
  radiantForest,
  novaCrimson,
  // Dashboard
  dbBronze,
  dbSilver,
  dbGold,
  dbPlatinum,
  dbDiamond,
  dbOmega,
  dbApex,
  // Rank
  rankElite,
  rankMaster,
  rankLegend,
  rank10,
  rank9,
  rank8,
  rank7,
  rank6,
  rank5,
  rank4,
  rank3,
  rank2,
  rank1,
}

/// Where the reward was generated from.
enum RewardSource {
  dayTask,
  weekTask,
  longGoal,
  bucket,
  diary,
  dashboard,
  globalRank,
}

// ─────────────────────────────────────────────────────────────────────────────
// EXTENSIONS
// ─────────────────────────────────────────────────────────────────────────────

extension RewardTierX on RewardTier {
  int get level {
    switch (this) {
      // CORE
      case RewardTier.spark:
        return 1;
      case RewardTier.flame:
        return 2;
      case RewardTier.ember:
        return 3;
      case RewardTier.blaze:
        return 4;
      case RewardTier.crystal:
        return 5;
      case RewardTier.prism:
        return 6;
      case RewardTier.radiant:
        return 7;
      case RewardTier.nova:
        return 8;
      // DASHBOARD
      case RewardTier.dashboardBronze:
        return 9;
      case RewardTier.dashboardSilver:
        return 10;
      case RewardTier.dashboardGold:
        return 11;
      case RewardTier.dashboardPlatinum:
        return 12;
      case RewardTier.dashboardDiamond:
        return 13;
      case RewardTier.dashboardOmega:
        return 14;
      case RewardTier.dashboardApex:
        return 15;
      // GLOBAL RANK
      case RewardTier.rankElite:
        return 16;
      case RewardTier.rankMaster:
        return 17;
      case RewardTier.rankLegend:
        return 18;
      case RewardTier.rank10:
        return 19;
      case RewardTier.rank9:
        return 20;
      case RewardTier.rank8:
        return 21;
      case RewardTier.rank7:
        return 22;
      case RewardTier.rank6:
        return 23;
      case RewardTier.rank5:
        return 24;
      case RewardTier.rank4:
        return 25;
      case RewardTier.rank3:
        return 26;
      case RewardTier.rank2:
        return 27;
      case RewardTier.rank1:
        return 28;
    }
  }

  bool get isDiamond => level >= 5 && level <= 8;
  bool get isDashboard => level >= 9 && level <= 15;
  bool get isRank => level >= 16 && level <= 28;
  bool get isGem => level >= 1 && level <= 4;
  bool get earned => true;

  RewardSource get defaultSource {
    if (isDashboard) return RewardSource.dashboard;
    if (isRank) return RewardSource.globalRank;
    return RewardSource.dayTask;
  }
}

extension RewardColorX on RewardColor {
  String get hexCode {
    switch (this) {
      // Core
      case RewardColor.sparkBlue:
        return '#3B82F6'; // Bright Blue
      case RewardColor.flameSilver:
        return '#94A3B8'; // Slate Silver
      case RewardColor.emberGreen:
        return '#10B981'; // Emerald
      case RewardColor.blazeOrange:
        return '#F97316'; // Vivid Orange
      case RewardColor.crystalDeepBlue:
        return '#1D4ED8'; // Royal Blue
      case RewardColor.prismWhite:
        return '#F8FAFC'; // Platinum
      case RewardColor.radiantForest:
        return '#F59E0B'; // Amber Gold (matches Crown 👑)
      case RewardColor.novaCrimson:
        return '#BE123C'; // Rose/Crimson
      // Dashboard
      case RewardColor.dbBronze:
        return '#10B981'; // Emerald (matches Luck 🍀)
      case RewardColor.dbSilver:
        return '#38BDF8'; // Comet Blue (matches ☄️)
      case RewardColor.dbGold:
        return '#EAB308'; // Pure Gold
      case RewardColor.dbPlatinum:
        return '#94A3B8'; // Light Platinum
      case RewardColor.dbDiamond:
        return '#2563EB'; // Diamond Blue
      case RewardColor.dbOmega:
        return '#7C3AED'; // Deep Purple
      case RewardColor.dbApex:
        return '#F59E0B'; // Amber Gold
      // Rank
      case RewardColor.rankElite:
        return '#16A34A'; // Dragon Green
      case RewardColor.rankMaster:
        return '#F59E0B'; // Amber
      case RewardColor.rankLegend:
        return '#15803D'; // Emerald
      case RewardColor.rank10:
        return '#1E293B'; // Obsidian
      case RewardColor.rank9:
        return '#DC2626'; // Crimson
      case RewardColor.rank8:
        return '#2563EB'; // Sapphire
      case RewardColor.rank7:
        return '#10B981'; // Emerald Sage
      case RewardColor.rank6:
        return '#9333EA'; // Amethyst
      case RewardColor.rank5:
        return '#EAB308'; // Pure Gold (formerly Godsend)
      case RewardColor.rank4:
        return '#06B6D4'; // Ice Cyan (formerly Icon)
      case RewardColor.rank3:
        return '#6366F1'; // Indigo (formerly Vanguard)
      case RewardColor.rank2:
        return '#F59E0B'; // Solar Champion Gold
      case RewardColor.rank1:
        return '#D946EF'; // Mystical Pink (formerly Sentinel)
    }
  }

  int get argb {
    final hex = hexCode.replaceFirst('#', '');
    return int.parse('FF$hex', radix: 16);
  }
}

extension RewardSourceX on RewardSource {
  String get label {
    switch (this) {
      case RewardSource.dayTask:
        return 'Daily Task';
      case RewardSource.weekTask:
        return 'Weekly Task';
      case RewardSource.longGoal:
        return 'Long-term Goal';
      case RewardSource.bucket:
        return 'Bucket List';
      case RewardSource.diary:
        return 'Diary Entry';
      case RewardSource.dashboard:
        return 'Dashboard';
      case RewardSource.globalRank:
        return 'Global Rank';
    }
  }
}
