#import "NoteExport.h"
#import "SuggestedFilename.h"
#include <errno.h>
#include <fcntl.h>
#include <unistd.h>

static const NSUInteger NPFilenameByteLimit = 255;

@interface NPNoteExport ()
@property (nonatomic, copy, readwrite) NSArray<NSURL *> *exportedFiles;
@property (nonatomic, copy, readwrite) NSArray<NSString *> *skippedNotes;
@property (nonatomic, copy) NSString *folderName;
@end

@implementation NPNoteExport

- (NSString *)summary {
    NSUInteger exported = self.exportedFiles.count;
    NSUInteger total = exported + self.skippedNotes.count;
    NSString *count = exported == total ? [NSString stringWithFormat:@"%lu", (unsigned long)total] :
        [NSString stringWithFormat:@"%lu of %lu", (unsigned long)exported, (unsigned long)total];
    return [NSString stringWithFormat:@"Exported %@ %@ to “%@”.", count, total == 1 ? @"note" : @"notes", self.folderName];
}

- (NSString *)details {
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    if (self.skippedNotes.count) {
        [lines addObject:@"Skipped:"];
        [lines addObjectsFromArray:self.skippedNotes];
    }
    if (self.exportedFiles.count) {
        if (lines.count) [lines addObject:@""];
        [lines addObject:@"Exported:"];
        [lines addObjectsFromArray:[self.exportedFiles valueForKey:@"lastPathComponent"]];
    }
    return [lines componentsJoinedByString:@"\n"];
}

@end

static NPNote *CurrentNote(NPNote *note) {
    if (!note.needsFileRefresh || note.dirty || !note.filePath) return note;
    // Tabs that haven't been opened yet can be behind their files. Read the file without updating the tab.
    NPNote *current = [NPNote new];
    if ([current readFileFromURL:[NSURL fileURLWithPath:note.filePath] error:NULL] == NPFileReadFailed) return note;
    return [current.fileContentDigest isEqualToData:note.fileContentDigest] ? note : current;
}

static NSString *ExportFilename(NPNote *note) {
    BOOL formatted = NPHasMarkdownFormatting(note.formatting);
    if (!note.filePath) return NPSuggestedFilename(note.text, formatted ? @"md" : @"txt");
    NSString *name = note.filePath.lastPathComponent;
    if (!formatted || NPPathUsesMarkdown(name)) return name;
    return [name.stringByDeletingPathExtension stringByAppendingString:@".md"];
}

static NSString *NumberedFilename(NSString *filename, NSUInteger number) {
    if (number == 1 && [filename lengthOfBytesUsingEncoding:NSUTF8StringEncoding] <= NPFilenameByteLimit) return filename;
    NSString *stem = filename.stringByDeletingPathExtension;
    NSString *suffix = number == 1 ? @"" : [NSString stringWithFormat:@" %lu", (unsigned long)number];
    NSString *ending = suffix;
    if (filename.pathExtension.length) ending = [ending stringByAppendingFormat:@".%@", filename.pathExtension];
    NSUInteger endingLength = [ending lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
    if (endingLength >= NPFilenameByteLimit) {
        // An unusually long extension can itself leave no room for the suffix.
        stem = filename;
        ending = suffix;
        endingLength = [ending lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
    }
    while (stem.length && [stem lengthOfBytesUsingEncoding:NSUTF8StringEncoding] + endingLength > NPFilenameByteLimit) {
        stem = [stem substringToIndex:[stem rangeOfComposedCharacterSequenceAtIndex:stem.length - 1].location];
    }
    return [stem stringByAppendingString:ending];
}

static NSSet<NSString *> *ReservedNames(NSArray<NPNote *> *notes, NSURL *folder) {
    // A restored tab may still point at a missing file. Recreating that path
    // would make a later refresh replace the tab's contents with another note.
    NSMutableSet *names = [NSMutableSet set];
    NSString *destination = folder.path.stringByResolvingSymlinksInPath;
    for (NPNote *note in notes) {
        if (!note.filePath.length) continue;
        NSString *parent = note.filePath.stringByDeletingLastPathComponent.stringByResolvingSymlinksInPath;
        if ([parent caseInsensitiveCompare:destination] == NSOrderedSame) {
            [names addObject:note.filePath.lastPathComponent.precomposedStringWithCanonicalMapping.lowercaseString];
        }
    }
    return names;
}

static NSURL *WriteCopy(NSData *data, NSURL *folder, NSString *filename, NSSet<NSString *> *reserved, NSError **error) {
    for (NSUInteger number = 1; ; number++) {
        NSString *name = NumberedFilename(filename, number);
        if ([reserved containsObject:name.precomposedStringWithCanonicalMapping.lowercaseString]) continue;
        NSURL *url = [folder URLByAppendingPathComponent:name isDirectory:NO];
        // Create exclusively so a failed open never removes someone else's file.
        int fd = open(url.fileSystemRepresentation, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0666);
        if (fd < 0) {
            int code = errno;
            if (code == EEXIST) continue;
            *error = [NSError errorWithDomain:NSPOSIXErrorDomain code:code userInfo:@{NSURLErrorKey: url}];
            return nil;
        }
        NSFileHandle *file = [[NSFileHandle alloc] initWithFileDescriptor:fd closeOnDealloc:YES];
        BOOL written = [file writeData:data error:error];
        BOOL closed = [file closeAndReturnError:written ? error : NULL];
        if (written && closed) return url;
        unlink(url.fileSystemRepresentation);
        return nil;
    }
}

NPNoteExport *NPExportNotes(NSArray<NPNote *> *notes, NSURL *folder, NPMarkdownTextMode preferredMode) {
    NSMutableArray<NSURL *> *exported = [NSMutableArray array];
    NSMutableArray<NSString *> *skipped = [NSMutableArray array];
    NSSet *reserved = ReservedNames(notes, folder);
    for (NPNote *openNote in notes) {
        NPNote *note = CurrentNote(openNote);
        NSString *filename = ExportFilename(note);
        NSError *error = nil;
        NSData *data = [note fileContentsForURL:[folder URLByAppendingPathComponent:filename isDirectory:NO]
                                  preferredMode:preferredMode savedText:NULL error:&error];
        NSURL *url = data ? WriteCopy(data, folder, filename, reserved, &error) : nil;
        if (url) [exported addObject:url];
        else [skipped addObject:[NSString stringWithFormat:@"%@: %@", filename, error.localizedDescription]];
    }
    NPNoteExport *result = [NPNoteExport new];
    result.exportedFiles = exported;
    result.skippedNotes = skipped;
    result.folderName = folder.lastPathComponent;
    return result;
}
