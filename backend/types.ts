/* eslint-disable */
// AUTO-GENERATED — DO NOT EDIT
// Run migrations to regenerate.

export type Json =
  | string
  | number
  | boolean
  | null
  | { [key: string]: Json | undefined }
  | Json[]

export type Database = {
  // Allows to automatically instantiate createClient with right options
  // instead of createClient<Database, { PostgrestVersion: 'XX' }>(URL, KEY)
  __InternalSupabase: {
    PostgrestVersion: "14.18"
  }
  public: {
    Tables: {
      ai_insight_jobs: {
        Row: {
          completion_tokens: number | null
          cost_estimate_usd: number | null
          created_at: string
          error: string | null
          id: string
          play_id: string
          prompt_tokens: number | null
          result: Json | null
          status: string
          updated_at: string
          user_id: string
        }
        Insert: {
          completion_tokens?: number | null
          cost_estimate_usd?: number | null
          created_at?: string
          error?: string | null
          id?: string
          play_id: string
          prompt_tokens?: number | null
          result?: Json | null
          status?: string
          updated_at?: string
          user_id: string
        }
        Update: {
          completion_tokens?: number | null
          cost_estimate_usd?: number | null
          created_at?: string
          error?: string | null
          id?: string
          play_id?: string
          prompt_tokens?: number | null
          result?: Json | null
          status?: string
          updated_at?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "ai_insight_jobs_play_id_fkey"
            columns: ["play_id"]
            isOneToOne: false
            referencedRelation: "plays"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "ai_insight_jobs_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      daily_progress: {
        Row: {
          day: string
          reps: number
          updated_at: string
          user_id: string
        }
        Insert: {
          day: string
          reps?: number
          updated_at?: string
          user_id: string
        }
        Update: {
          day?: string
          reps?: number
          updated_at?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "daily_progress_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      onboarding_events: {
        Row: {
          anon_id: string | null
          answer: string | null
          created_at: string
          event: string
          id: string
          screen: string
          user_id: string | null
        }
        Insert: {
          anon_id?: string | null
          answer?: string | null
          created_at?: string
          event: string
          id?: string
          screen: string
          user_id?: string | null
        }
        Update: {
          anon_id?: string | null
          answer?: string | null
          created_at?: string
          event?: string
          id?: string
          screen?: string
          user_id?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "onboarding_events_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      plays: {
        Row: {
          ai_insights: Json | null
          ai_score: number | null
          created_at: string | null
          deleted: boolean
          downfield_sign: number
          duration: number
          frame_height: number
          frame_width: number
          id: string
          insights: Json
          metrics: Json
          played_at: string
          position: string
          samples: Json
          source: string
          title: string
          updated_at: string
          user_id: string
          video_file_name: string | null
          video_uploaded: boolean
          yards_across: number
        }
        Insert: {
          ai_insights?: Json | null
          ai_score?: number | null
          created_at?: string | null
          deleted?: boolean
          downfield_sign?: number
          duration?: number
          frame_height?: number
          frame_width?: number
          id: string
          insights?: Json
          metrics?: Json
          played_at: string
          position: string
          samples?: Json
          source: string
          title: string
          updated_at?: string
          user_id: string
          video_file_name?: string | null
          video_uploaded?: boolean
          yards_across?: number
        }
        Update: {
          ai_insights?: Json | null
          ai_score?: number | null
          created_at?: string | null
          deleted?: boolean
          downfield_sign?: number
          duration?: number
          frame_height?: number
          frame_width?: number
          id?: string
          insights?: Json
          metrics?: Json
          played_at?: string
          position?: string
          samples?: Json
          source?: string
          title?: string
          updated_at?: string
          user_id?: string
          video_file_name?: string | null
          video_uploaded?: boolean
          yards_across?: number
        }
        Relationships: [
          {
            foreignKeyName: "plays_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      profiles: {
        Row: {
          avatar_url: string | null
          calibration_confirmed: boolean
          created_at: string | null
          daily_goal: number
          downfield_right: boolean
          email: string | null
          free_analysis_used: boolean
          id: string
          name: string | null
          onboarding: Json | null
          position: string | null
          updated_at: string | null
          yards_across: number
        }
        Insert: {
          avatar_url?: string | null
          calibration_confirmed?: boolean
          created_at?: string | null
          daily_goal?: number
          downfield_right?: boolean
          email?: string | null
          free_analysis_used?: boolean
          id: string
          name?: string | null
          onboarding?: Json | null
          position?: string | null
          updated_at?: string | null
          yards_across?: number
        }
        Update: {
          avatar_url?: string | null
          calibration_confirmed?: boolean
          created_at?: string | null
          daily_goal?: number
          downfield_right?: boolean
          email?: string | null
          free_analysis_used?: boolean
          id?: string
          name?: string | null
          onboarding?: Json | null
          position?: string | null
          updated_at?: string | null
          yards_across?: number
        }
        Relationships: []
      }
      throws: {
        Row: {
          air_time: number
          arc_height_yds: number
          created_at: string | null
          deleted: boolean
          distance_yds: number
          id: string
          number: number
          result: string
          thrown_at: string
          updated_at: string
          user_id: string
          velocity_mph: number
        }
        Insert: {
          air_time: number
          arc_height_yds: number
          created_at?: string | null
          deleted?: boolean
          distance_yds: number
          id: string
          number: number
          result?: string
          thrown_at: string
          updated_at?: string
          user_id: string
          velocity_mph: number
        }
        Update: {
          air_time?: number
          arc_height_yds?: number
          created_at?: string | null
          deleted?: boolean
          distance_yds?: number
          id?: string
          number?: number
          result?: string
          thrown_at?: string
          updated_at?: string
          user_id?: string
          velocity_mph?: number
        }
        Relationships: [
          {
            foreignKeyName: "throws_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
    }
    Views: {
      [_ in never]: never
    }
    Functions: {
      user_id: { Args: never; Returns: string }
    }
    Enums: {
      [_ in never]: never
    }
    CompositeTypes: {
      [_ in never]: never
    }
  }
}

type DatabaseWithoutInternals = Omit<Database, "__InternalSupabase">

type DefaultSchema = DatabaseWithoutInternals[Extract<keyof Database, "public">]

export type Tables<
  DefaultSchemaTableNameOrOptions extends
    | keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
        DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
      DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])[TableName] extends {
      Row: infer R
    }
    ? R
    : never
  : DefaultSchemaTableNameOrOptions extends keyof (DefaultSchema["Tables"] &
        DefaultSchema["Views"])
    ? (DefaultSchema["Tables"] &
        DefaultSchema["Views"])[DefaultSchemaTableNameOrOptions] extends {
        Row: infer R
      }
      ? R
      : never
    : never

export type TablesInsert<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Insert: infer I
    }
    ? I
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Insert: infer I
      }
      ? I
      : never
    : never

export type TablesUpdate<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Update: infer U
    }
    ? U
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Update: infer U
      }
      ? U
      : never
    : never

export type Enums<
  DefaultSchemaEnumNameOrOptions extends
    | keyof DefaultSchema["Enums"]
    | { schema: keyof DatabaseWithoutInternals },
  EnumName extends (DefaultSchemaEnumNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"]
    : never) = never,
> = DefaultSchemaEnumNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"][EnumName]
  : DefaultSchemaEnumNameOrOptions extends keyof DefaultSchema["Enums"]
    ? DefaultSchema["Enums"][DefaultSchemaEnumNameOrOptions]
    : never

export type CompositeTypes<
  PublicCompositeTypeNameOrOptions extends
    | keyof DefaultSchema["CompositeTypes"]
    | { schema: keyof DatabaseWithoutInternals },
  CompositeTypeName extends (PublicCompositeTypeNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"]
    : never) = never,
> = PublicCompositeTypeNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"][CompositeTypeName]
  : PublicCompositeTypeNameOrOptions extends keyof DefaultSchema["CompositeTypes"]
    ? DefaultSchema["CompositeTypes"][PublicCompositeTypeNameOrOptions]
    : never

export const Constants = {
  public: {
    Enums: {},
  },
} as const
