#import "KanbanBoard.h"

static const NSUInteger NPKanbanArchiveVersion = 1;

static BOOL HasCardText(NSString *text) {
    return [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length > 0;
}

@interface NPKanbanBoard ()
@property (nonatomic, strong) NSMutableArray<NSMutableArray<NSString *> *> *columns;
@end

@implementation NPKanbanBoard

- (instancetype)init {
    self = [super init];
    if (self) {
        _columns = [NSMutableArray arrayWithCapacity:NPKanbanColumnCount];
        for (NSUInteger index = 0; index < NPKanbanColumnCount; index++) {
            [_columns addObject:[NSMutableArray array]];
        }
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone {
    NPKanbanBoard *copy = [[NPKanbanBoard allocWithZone:zone] init];
    for (NSUInteger index = 0; index < NPKanbanColumnCount; index++) {
        copy.columns[index] = [self.columns[index] mutableCopy];
    }
    return copy;
}

- (NSArray<NSString *> *)cardsInColumn:(NPKanbanColumn)column {
    return column < NPKanbanColumnCount ? [self.columns[column] copy] : @[];
}

- (BOOL)addCard:(NSString *)text toColumn:(NPKanbanColumn)column {
    if (column >= NPKanbanColumnCount || !HasCardText(text)) return NO;
    [self.columns[column] addObject:[text copy]];
    return YES;
}

- (BOOL)editCardAtIndex:(NSUInteger)index inColumn:(NPKanbanColumn)column text:(NSString *)text {
    if (column >= NPKanbanColumnCount || index >= self.columns[column].count || !HasCardText(text)) return NO;
    if ([self.columns[column][index] isEqualToString:text]) return NO;
    self.columns[column][index] = [text copy];
    return YES;
}

- (BOOL)moveCardAtIndex:(NSUInteger)index fromColumn:(NPKanbanColumn)source toColumn:(NPKanbanColumn)destination {
    if (destination >= NPKanbanColumnCount || source == destination) return NO;
    return [self moveCardAtIndex:index fromColumn:source toColumn:destination
                  insertionIndex:self.columns[destination].count];
}

- (BOOL)moveCardAtIndex:(NSUInteger)index fromColumn:(NPKanbanColumn)source toColumn:(NPKanbanColumn)destination
         insertionIndex:(NSUInteger)insertionIndex {
    if (source >= NPKanbanColumnCount || destination >= NPKanbanColumnCount) return NO;
    NSMutableArray<NSString *> *sourceCards = self.columns[source];
    NSMutableArray<NSString *> *destinationCards = self.columns[destination];
    if (index >= sourceCards.count || insertionIndex > destinationCards.count) return NO;

    if (source == destination) {
        if (insertionIndex > index) insertionIndex--;
        if (insertionIndex == index) return NO;
    }

    NSString *card = sourceCards[index];
    [sourceCards removeObjectAtIndex:index];
    [destinationCards insertObject:card atIndex:insertionIndex];
    return YES;
}

- (BOOL)removeCardAtIndex:(NSUInteger)index inColumn:(NPKanbanColumn)column {
    if (column >= NPKanbanColumnCount || index >= self.columns[column].count) return NO;
    [self.columns[column] removeObjectAtIndex:index];
    return YES;
}

- (BOOL)decodeColumns:(id)columns {
    if (![columns isKindOfClass:NSArray.class] || [columns count] != NPKanbanColumnCount) return NO;
    for (NPKanbanColumn column = NPKanbanColumnToDo; column < NPKanbanColumnCount; column++) {
        id cards = columns[column];
        if (![cards isKindOfClass:NSArray.class]) return NO;
        for (id text in cards) {
            if (![text isKindOfClass:NSString.class] || ![self addCard:text toColumn:column]) return NO;
        }
    }
    return YES;
}

+ (instancetype)loadFromURL:(NSURL *)url error:(NSError **)error {
    NSError *readError = nil;
    NSData *data = [NSData dataWithContentsOfURL:url options:0 error:&readError];
    if (!data) {
        if ([readError.domain isEqualToString:NSCocoaErrorDomain] &&
            (readError.code == NSFileReadNoSuchFileError || readError.code == NSFileNoSuchFileError)) {
            return [self new];
        }
        if (error) *error = readError;
        return nil;
    }

    id archive = [NSJSONSerialization JSONObjectWithData:data options:0 error:&readError];
    if (!archive) {
        if (error) *error = readError;
        return nil;
    }
    if ([archive isKindOfClass:NSDictionary.class]) {
        id version = archive[@"version"];
        if ([version isKindOfClass:NSNumber.class] && CFGetTypeID((__bridge CFTypeRef)version) != CFBooleanGetTypeID() &&
            [version isEqualToNumber:@(NPKanbanArchiveVersion)]) {
            NPKanbanBoard *board = [self new];
            if ([board decodeColumns:archive[@"columns"]]) return board;
        }
    }

    if (error) {
        *error = [NSError errorWithDomain:@"com.kudala.notepad.kanban" code:1
                                 userInfo:@{NSLocalizedDescriptionKey: @"The saved Kanban board has an invalid or unsupported format."}];
    }
    return nil;
}

- (BOOL)writeToURL:(NSURL *)url replacingBoard:(NPKanbanBoard *)expected conflictingBoard:(NPKanbanBoard **)conflictingBoard
                error:(NSError **)error {
    if (conflictingBoard) *conflictingBoard = nil;
    NSDictionary *archive = @{@"version": @(NPKanbanArchiveVersion), @"columns": self.columns};
    NSData *data = [NSJSONSerialization dataWithJSONObject:archive options:0 error:error];
    if (!data) return NO;
    if (![NSFileManager.defaultManager createDirectoryAtURL:url.URLByDeletingLastPathComponent
                               withIntermediateDirectories:YES
                                                attributes:@{NSFilePosixPermissions: @0700}
                                                     error:error]) return NO;

    NSFileCoordinator *coordinator = [[NSFileCoordinator alloc] initWithFilePresenter:nil];
    __block BOOL saved = NO;
    __block NSError *saveError = nil;
    __block NPKanbanBoard *latestBoard = nil;
    NSError *coordinationError = nil;
    [coordinator coordinateWritingItemAtURL:url options:NSFileCoordinatorWritingForReplacing error:&coordinationError
                                  byAccessor:^(NSURL *coordinatedURL) {
        NPKanbanBoard *current = [NPKanbanBoard loadFromURL:coordinatedURL error:&saveError];
        if (!current) return;
        if (![current.columns isEqual:expected.columns]) {
            latestBoard = current;
            saveError = [NSError errorWithDomain:@"com.kudala.notepad.kanban" code:2 userInfo:@{
                NSLocalizedDescriptionKey: @"Another copy of Notepad saved changes to this board. Try your change again on the updated board."
            }];
            return;
        }
        saved = [data writeToURL:coordinatedURL options:NSDataWritingAtomic error:&saveError];
    }];
    if (conflictingBoard) *conflictingBoard = latestBoard;
    if (!saved && error) *error = coordinationError ?: saveError;
    return saved;
}

@end
