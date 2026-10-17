export interface Env {
  FIREBASE_PROJECT_ID: string;
  GOOGLE_CLIENT_EMAIL?: string;
  GOOGLE_PRIVATE_KEY?: string;
  FIREBASE_STORAGE_BUCKET?: string;
}

export interface AuthUser {
  uid: string;
  email?: string;
  claims: Record<string, unknown>;
}

export interface DriveTogetherDestination {
  name: string;
  latitude: number;
  longitude: number;
  placeId?: string;
}

export interface DriveTogetherTripSummary {
  distanceKm: number;
  durationSeconds: number;
  driverIndex: number;
  smoothnessScore: number;
  averageSpeedKmh: number;
  hardBrakingCount: number;
  hardAccelerationCount: number;
  hardCornerCount: number;
}

export type DriveTogetherStatus = 'lobby' | 'active' | 'completed' | 'cancelled';

export type ParticipantState =
  | 'invited'
  | 'joined'
  | 'ready'
  | 'driving'
  | 'arrived'
  | 'finished'
  | 'left'
  | 'declined';

export interface DriveTogetherParticipant {
  userId: string;
  state: ParticipantState;
  invitedAt?: any;
  joinedAt?: any;
  startedAt?: any;
  finishedAt?: any;
  leftAt?: any;
  arrivedAt?: any;
  tripId?: string | null;
  summary?: DriveTogetherTripSummary;
}

export interface DriveTogetherSession {
  id: string;
  hostUserId: string;
  status: DriveTogetherStatus;
  participantIds: string[];
  destination: DriveTogetherDestination | null;
  allowLateJoin: boolean;
  createdAt?: any;
  startedAt?: any;
  endedAt?: any;
}
