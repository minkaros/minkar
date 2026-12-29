MK_WERROR = no
FRAMEWORK = CoreData
FMWK_VERSION = A
FMWK_COMPAT_VERSION = 1.0.0
SUBDIR =

SRCS= \
CoreDataErrors.m \
NSAtomicStore.m \
NSAtomicStoreCacheNode.m \
NSAttributeDescription.m \
NSEntityDescription.m \
NSFetchRequest.m \
NSFetchedPropertyDescription.m \
NSInMemoryPersistentStore.m \
NSManagedObject.m \
NSManagedObjectContext.m \
NSManagedObjectID.m \
NSManagedObjectModel.m \
NSManagedObjectMutableSet.m \
NSManagedObjectSet.m \
NSManagedObjectSetEnumerator.m \
NSPersistentStore.m \
NSPersistentStoreCoordinator.m \
NSPropertyDescription.m \
NSRelationshipDescription.m \
NSSQLitePersistentStore.m \
NSXMLPersistentStore.m 

HEADERS= \
CoreData.h \
CoreDataErrors.h \
CoreDataExports.h \
NSAtomicStore.h \
NSAtomicStoreCacheNode.h \
NSAttributeDescription.h \
NSEntityDescription.h \
NSFetchRequest.h \
NSFetchedPropertyDescription.h \
NSManagedObject.h \
NSManagedObjectContext.h \
NSManagedObjectID.h \
NSManagedObjectModel.h \
NSPersistentStore.h \
NSPersistentStoreCoordinator.h \
NSPropertyDescription.h \
NSRelationshipDescription.h

RESOURCES_FILES = Info.plist
RESOURCES_DIRS = English.lproj

CFLAGS = -I${.CURDIR:H} -fblocks
LDFLAGS = -framework Foundation -framework CoreFoundation -lobjc -lsqlite3

fmwk-install-hook:
.for dir in ${MINKAR_SDKROOT}/System/Library/Frameworks/ ${SYSROOT_DIR}/System/Library/Frameworks/
	mkdir -p ${dir}
	rsync -rlc ${.OBJDIR}/${FRAMEWORK}.framework ${dir}
.endfor

# Optimised: it was built without any -O.
CFLAGS += -O2
# Not part of the public API: under PrivateHeaders, where <CoreData/...> finds
# them inside the tree and the published SDK does not have them.
PRIVATE_HEADERS = \
	NSEntityDescription-Private.h \
	NSInMemoryPersistentStore.h \
	NSManagedObject-Private.h \
	NSManagedObjectContext-Private.h \
	NSManagedObjectID-Private.h \
	NSManagedObjectModel-Private.h \
	NSManagedObjectMutableSet.h \
	NSManagedObjectSet.h \
	NSManagedObjectSetEnumerator.h \
	NSPersistentStoreCoordinator-Private.h \
	NSPropertyDescription-Private.h \
	NSXMLPersistentStore.h

.include <minkar.framework.mk>
