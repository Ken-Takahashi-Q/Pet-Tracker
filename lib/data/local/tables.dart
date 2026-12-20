import 'package:drift/drift.dart';

enum EventType {
  // Daily care (one tap on Today)
  meal,
  water,
  walk,
  treat,
  potty,
  // Health
  vaccine,
  vetVisit,
  medication,
  weight,
  symptom,
  grooming,
  // Money
  expense,
  // Memories
  milestone,
  photo,
  note,
  trip,
  // Records
  document,
  renewal,
}

enum EventCategory { dailyCare, health, money, memories, records }

extension EventTypeX on EventType {
  /// Category is derived in code, never stored.
  EventCategory get category => switch (this) {
    EventType.meal ||
    EventType.water ||
    EventType.walk ||
    EventType.treat ||
    EventType.potty => EventCategory.dailyCare,
    EventType.vaccine ||
    EventType.vetVisit ||
    EventType.medication ||
    EventType.weight ||
    EventType.symptom ||
    EventType.grooming => EventCategory.health,
    EventType.expense => EventCategory.money,
    EventType.milestone ||
    EventType.photo ||
    EventType.note ||
    EventType.trip => EventCategory.memories,
    EventType.document || EventType.renewal => EventCategory.records,
  };

  String get label => switch (this) {
    EventType.meal => 'Meal',
    EventType.water => 'Water',
    EventType.walk => 'Walk',
    EventType.treat => 'Treat',
    EventType.potty => 'Potty',
    EventType.vaccine => 'Vaccine',
    EventType.vetVisit => 'Vet visit',
    EventType.medication => 'Medication',
    EventType.weight => 'Weight',
    EventType.symptom => 'Symptom',
    EventType.grooming => 'Grooming',
    EventType.expense => 'Expense',
    EventType.milestone => 'Milestone',
    EventType.photo => 'Photo',
    EventType.note => 'Note',
    EventType.trip => 'Trip',
    EventType.document => 'Document',
    EventType.renewal => 'Renewal',
  };
}

enum ReminderStatus { active, paused, done }

/// Every synced table has: string UUID id, household_id (except households),
/// created_by, updated_at, deleted_at (soft delete). This keeps later sync easy.

class Households extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get createdBy => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class Pets extends Table {
  TextColumn get id => text()();
  TextColumn get householdId => text().references(Households, #id)();
  TextColumn get name => text()();
  TextColumn get gender => text().nullable()(); // 'male', 'female', or null
  TextColumn get species => text()(); // dog, cat, rabbit, bird, ... free text
  TextColumn get breed => text().nullable()();
  DateTimeColumn get birthDate => dateTime().nullable()();
  DateTimeColumn get adoptionDate => dateTime().nullable()();
  TextColumn get sizeClass =>
      text().nullable()(); // body size: small, medium, large
  TextColumn get foodPortion => text().withDefault(
    const Constant('medium'),
  )(); // remembered: small, medium, large
  TextColumn get microchip => text().nullable()();
  TextColumn get photoRef => text().nullable()(); // local photo identifier
  TextColumn get notes => text().nullable()();
  DateTimeColumn get passedAwayAt => dateTime().nullable()();
  TextColumn get memorialNote => text().nullable()();
  TextColumn get createdBy => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class Events extends Table {
  TextColumn get id => text()();
  TextColumn get householdId => text().references(Households, #id)();
  TextColumn get petId => text().references(Pets, #id)();
  TextColumn get type => textEnum<EventType>()();
  TextColumn get subtype =>
      text().nullable()(); // legacy SQL name; stores a stable subcategory ID
  DateTimeColumn get occurredAt => dateTime()();
  TextColumn get title => text()();
  TextColumn get note => text().nullable()();
  RealColumn get value => real().nullable()(); // e.g. weight in kg
  IntColumn get amountMinor =>
      integer().nullable()(); // cost in minor units (cents)
  TextColumn get currency => text().nullable()();
  TextColumn get mediaRef => text().nullable()(); // local photo reference
  TextColumn get reminderId =>
      text().nullable()(); // set when created by completing a reminder
  TextColumn get groupId =>
      text().nullable()(); // shared by events created together for several pets
  TextColumn get createdBy => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class Reminders extends Table {
  TextColumn get id => text()();
  TextColumn get householdId => text().references(Households, #id)();
  TextColumn get petId => text().references(Pets, #id)();
  TextColumn get title => text()();
  TextColumn get eventType =>
      textEnum<EventType>()(); // type created on completion
  TextColumn get subtype =>
      text().nullable()(); // legacy SQL name; stores a stable subcategory ID
  DateTimeColumn get anchor =>
      dateTime()(); // first due date; later dates computed from it
  IntColumn get repeatEvery => integer().nullable()(); // null = one-off
  TextColumn get repeatUnit => text().nullable()(); // day, week, month, year
  DateTimeColumn get nextDue => dateTime()();
  IntColumn get leadDays => integer().withDefault(const Constant(0))();
  IntColumn get leadMinutes =>
      integer().nullable()(); // notify-before in minutes; null = use leadDays
  TextColumn get note =>
      text().nullable()(); // copied to the event on completion
  TextColumn get status => textEnum<ReminderStatus>()();
  TextColumn get createdBy => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}
