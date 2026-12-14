
#include <qpa/qplatformintegrationplugin.h>

#include "koboplatformintegration.h"

class KindlePlatformIntegrationPlugin : public QPlatformIntegrationPlugin
{
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QPlatformIntegrationFactoryInterface_iid FILE "../kindleplatformplugin.json")

public:
    QPlatformIntegration* create(const QString&, const QStringList&) override;
};

QPlatformIntegration* KindlePlatformIntegrationPlugin::create(const QString& system,
                                                              const QStringList& paramList)
{
    if (!system.compare("kindle", Qt::CaseInsensitive))
        return new KoboPlatformIntegration(paramList);

    return nullptr;
}

#include "main.moc"
