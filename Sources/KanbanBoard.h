#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSUInteger, NPKanbanColumn) {
    NPKanbanColumnToDo,
    NPKanbanColumnDoing,
    NPKanbanColumnDone,
    NPKanbanColumnCount,
};

@interface NPKanbanBoard : NSObject <NSCopying>

- (NSArray<NSString *> *)cardsInColumn:(NPKanbanColumn)column;
- (BOOL)addCard:(NSString *)text toColumn:(NPKanbanColumn)column;
- (BOOL)editCardAtIndex:(NSUInteger)index inColumn:(NPKanbanColumn)column text:(NSString *)text;
- (BOOL)moveCardAtIndex:(NSUInteger)index fromColumn:(NPKanbanColumn)source toColumn:(NPKanbanColumn)destination;
// The insertion index is a gap in the destination's original order, including the gap after its last card.
- (BOOL)moveCardAtIndex:(NSUInteger)index fromColumn:(NPKanbanColumn)source toColumn:(NPKanbanColumn)destination
         insertionIndex:(NSUInteger)insertionIndex;
- (BOOL)removeCardAtIndex:(NSUInteger)index inColumn:(NPKanbanColumn)column;

+ (nullable instancetype)loadFromURL:(NSURL *)url error:(NSError * _Nullable * _Nullable)error;
// The expected board is the state the editor displayed when the user made the change.
// On a conflict, return the current board so the editor can reload it and ask the user to retry.
- (BOOL)writeToURL:(NSURL *)url replacingBoard:(NPKanbanBoard *)expected
    conflictingBoard:(NPKanbanBoard * _Nullable * _Nullable)conflictingBoard
                error:(NSError * _Nullable * _Nullable)error;

@end

NS_ASSUME_NONNULL_END
