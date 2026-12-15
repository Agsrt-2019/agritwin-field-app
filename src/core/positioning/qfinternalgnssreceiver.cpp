/***************************************************************************
 qfinternalgnssreceiver.cpp - QfInternalGnssReceiver

 ---------------------
 begin                : 22.05.2022
 copyright            : (C) 2022 by Mathieu Pellerin
 email                : mathieu at opengis dot ch
 ***************************************************************************
 *                                                                         *
 *   This program is free software; you can redistribute it and/or modify  *
 *   it under the terms of the GNU General Public License as published by  *
 *   the Free Software Foundation; either version 2 of the License, or     *
 *   (at your option) any later version.                                   *
 *                                                                         *
 ***************************************************************************/

#include "qfield.h"
#include "qfinternalgnssreceiver.h"
#include "qfpositioningsource.h"

#include <cmath>
#include <limits>


QfInternalGnssReceiver::QfInternalGnssReceiver( QObject *parent )
  : QfAbstractGnssReceiver( parent )
  , mGeoPositionSource( std::unique_ptr<QGeoPositionInfoSource>( QGeoPositionInfoSource::createDefaultSource( { { "desktopId", QStringLiteral( "opengis.ch.%1" ).arg( Qfield::appName ) }, { "allowAutoPause", false } }, nullptr ) ) )
  , mGeoSatelliteSource( std::unique_ptr<QGeoSatelliteInfoSource>( QGeoSatelliteInfoSource::createDefaultSource( { { "desktopId", QStringLiteral( "opengis.ch.%1" ).arg( Qfield::appName ) } }, nullptr ) ) )
{
  if ( mGeoPositionSource )
  {
    mGeoPositionSource->setPreferredPositioningMethods( QGeoPositionInfoSource::AllPositioningMethods );
    mGeoPositionSource->setUpdateInterval( 1000 );

    connect( mGeoPositionSource.get(), &QGeoPositionInfoSource::positionUpdated, this, &QfInternalGnssReceiver::handlePositionUpdated );
    connect( mGeoPositionSource.get(), qOverload<QGeoPositionInfoSource::Error>( &QGeoPositionInfoSource::errorOccurred ), this, &QfInternalGnssReceiver::handleError );

    setSocketState( QAbstractSocket::ConnectedState );

    setValid( true );
  }

  if ( mGeoSatelliteSource )
  {
    mGeoSatelliteSource->setUpdateInterval( 1000 );

    connect( mGeoSatelliteSource.get(), &QGeoSatelliteInfoSource::satellitesInUseUpdated, this, &QfInternalGnssReceiver::handleSatellitesInUseUpdated );
    connect( mGeoSatelliteSource.get(), &QGeoSatelliteInfoSource::satellitesInViewUpdated, this, &QfInternalGnssReceiver::handleSatellitesInViewUpdated );
    connect( mGeoSatelliteSource.get(), qOverload<QGeoSatelliteInfoSource::Error>( &QGeoSatelliteInfoSource::errorOccurred ), this, &QfInternalGnssReceiver::handleSatelliteError );
  }
}

QfInternalGnssReceiver::~QfInternalGnssReceiver()
{
  disconnectDevice();
}

void QfInternalGnssReceiver::handleDisconnectDevice()
{
  if ( mGeoPositionSource )
  {
    mGeoPositionSource->stopUpdates();
    mLastGnssPositionValid = false;
    mActive = false;
  }
  if ( mGeoSatelliteSource )
  {
    mGeoSatelliteSource->stopUpdates();
    mSatelliteInformationValid = false;
  }
}

void QfInternalGnssReceiver::handleConnectDevice()
{
  if ( mGeoPositionSource )
  {
    // Capture previous satellite position capture to keep track of _new_ satellite position for this session
    mSatellitePositionReceived = false;
    mSatellitePositionTimestamp = QDateTime();
    mSatellitePositionTimer.invalidate();
    mLastPositionFromSatellite = false;
    mPositionReceived = false;
    const QGeoPositionInfo satellitePosition = mGeoPositionSource->lastKnownPosition( true );
    mPreconnectSatellitePositionTimestamp = satellitePosition.isValid() ? satellitePosition.timestamp() : QDateTime();

    mGeoPositionSource->startUpdates();
    mActive = true;
  }
  if ( mGeoSatelliteSource )
  {
    mGeoSatelliteSource->startUpdates();
  }
}

void QfInternalGnssReceiver::handlePositionUpdated( const QGeoPositionInfo &positionInfo )
{
  const QGeoPositionInfo satellitePosition = mGeoPositionSource ? mGeoPositionSource->lastKnownPosition( true ) : QGeoPositionInfo();
  if ( !mSatellitePositionReceived )
  {
    if ( satellitePosition.isValid()
         && ( mPreconnectSatellitePositionTimestamp.isNull() || satellitePosition.timestamp() > mPreconnectSatellitePositionTimestamp ) )
    {
      // Fresh satellite fix received during this session
      mSatellitePositionReceived = true;
    }
  }

  // The last satellite position never expires by itself: without satellites (indoors, under trees)
  // the phone's other positions must take over instead of repeating an old one for ever
  if ( mSatellitePositionReceived
       && satellitePosition.isValid()
       && ( !mSatellitePositionTimer.isValid() || satellitePosition.timestamp() != mSatellitePositionTimestamp ) )
  {
    mSatellitePositionTimestamp = satellitePosition.timestamp();
    mSatellitePositionTimer.start();
  }

  const bool useSatellitePosition = mSatellitePositionReceived
                                    && satellitePosition.isValid()
                                    && mSatellitePositionTimer.isValid()
                                    && !mSatellitePositionTimer.hasExpired( 10000 );
  const bool sourceChanged = mPositionReceived && useSatellitePosition != mLastPositionFromSatellite;
  const QGeoPositionInfo pickedPositionInfo = useSatellitePosition ? satellitePosition : positionInfo;
  if ( mLastGnssPositionValid && !pickedPositionInfo.coordinate().isValid() )
  {
    return;
  }
  if ( mPositionReceived && pickedPositionInfo.timestamp() < mLastGnssPositionInformation.utcDateTime() && !sourceChanged )
  {
    return;
  }

  bool updatePositionInformation = sourceChanged;

  double latitude = mLastGnssPositionInformation.latitude();
  if ( !qgsDoubleNear( pickedPositionInfo.coordinate().latitude(), latitude ) )
  {
    latitude = pickedPositionInfo.coordinate().latitude();
    updatePositionInformation = true;
  }
  double longitude = mLastGnssPositionInformation.longitude();
  if ( !qgsDoubleNear( pickedPositionInfo.coordinate().longitude(), longitude ) )
  {
    longitude = pickedPositionInfo.coordinate().longitude();
    updatePositionInformation = true;
  }

  double antennaHeight = 0.0;
  if ( const QfPositioningSource *positioningSource = qobject_cast<QfPositioningSource *>( parent() ) )
  {
    antennaHeight = positioningSource->antennaHeight();
  }

  double elevation = mLastGnssPositionInformation.elevation();
  if ( !qgsDoubleNear( pickedPositionInfo.coordinate().altitude(), elevation ) )
  {
    elevation = pickedPositionInfo.coordinate().altitude() - antennaHeight;
    updatePositionInformation = true;
  }

  /**
   * Per Qt header documentation, the only details that are _always_ provided in an update are
   * the latitude, longitude, and elevation. Other attributes are not always served, we therefore
   * have to skip updating those until the next time they are present in an update.
   */
  std::function<double( QGeoPositionInfo::Attribute, double )> updateAttribute =
    [&pickedPositionInfo, &updatePositionInformation]( QGeoPositionInfo::Attribute attribute, double value ) -> double {
    if ( pickedPositionInfo.hasAttribute( attribute ) && !qgsDoubleNear( pickedPositionInfo.attribute( attribute ), value ) )
    {
      updatePositionInformation = true;
      return pickedPositionInfo.attribute( attribute );
    }
    return value;
  };

  std::function<double( QGeoPositionInfo::Attribute, double )> updateFallbackAttribute =
    [&pickedPositionInfo, &updatePositionInformation, &updateAttribute]( QGeoPositionInfo::Attribute attribute, double value ) -> double {
    if ( pickedPositionInfo.hasAttribute( attribute ) )
    {
      return updateAttribute( attribute, value );
    }

    if ( !std::isnan( value ) )
    {
      updatePositionInformation = true;
    }
    return std::numeric_limits<double>::quiet_NaN();
  };

  const bool fallbackFromSatellite = mSatellitePositionReceived && !useSatellitePosition;
  const auto &updatePickedAttribute = fallbackFromSatellite ? updateFallbackAttribute : updateAttribute;
  const double speed = updatePickedAttribute( QGeoPositionInfo::GroundSpeed, mLastGnssPositionInformation.speed() );
  const double direction = updatePickedAttribute( QGeoPositionInfo::Direction, mLastGnssPositionInformation.direction() );
  const double hacc = updatePickedAttribute( QGeoPositionInfo::HorizontalAccuracy, mLastGnssPositionInformation.hacc() );
  const double vacc = updatePickedAttribute( QGeoPositionInfo::VerticalAccuracy, mLastGnssPositionInformation.vacc() );
  const double verticalSpeed = updateAttribute( QGeoPositionInfo::VerticalSpeed, mLastGnssPositionInformation.verticalSpeed() );
  const double magneticVariation = updateAttribute( QGeoPositionInfo::MagneticVariation, mLastGnssPositionInformation.magneticVariation() );
  // A worker standing still must not look like a lost signal: pass on newer timestamps too
  if ( !updatePositionInformation && pickedPositionInfo.timestamp() > mLastGnssPositionInformation.utcDateTime() )
  {
    updatePositionInformation = true;
  }
  if ( updatePositionInformation )
  {
    mLastGnssPositionInformation = QfGnssPositionInformation( latitude,
                                                              longitude,
                                                              elevation,
                                                              speed,
                                                              direction,
                                                              mSatellitesInfo, 0, 0, 0,
                                                              hacc,
                                                              vacc,
                                                              pickedPositionInfo.timestamp(),
                                                              QChar(), 0, -1, static_cast<int>( mSatellitesID.size() ), QChar( 'A' ), mSatellitesID, mSatelliteInformationValid,
                                                              verticalSpeed,
                                                              magneticVariation,
                                                              0, mGeoPositionSource->sourceName() );
    mPositionReceived = true;
    mLastPositionFromSatellite = useSatellitePosition;
    emit lastGnssPositionInformationChanged( mLastGnssPositionInformation );
  }
}

void QfInternalGnssReceiver::handleSatellitesInUseUpdated( const QList<QGeoSatelliteInfo> &satellites )
{
  if ( satellites.isEmpty() )
    return;

  QList<int> satellitesID;
  for ( const QGeoSatelliteInfo &satellite : satellites )
  {
    satellitesID << satellite.satelliteIdentifier();
  }
  if ( mSatellitesID != satellitesID )
  {
    mSatelliteInformationValid = true;
    mSatellitesID = satellitesID;

    for ( QgsSatelliteInfo &satelliteInfo : mSatellitesInfo ) // Not const as items modified in loop
    {
      satelliteInfo.inUse = mSatellitesID.contains( satelliteInfo.id );
    }

    if ( mLastGnssPositionValid )
    {
      mLastGnssPositionInformation = QfGnssPositionInformation( mLastGnssPositionInformation.latitude(),
                                                                mLastGnssPositionInformation.longitude(),
                                                                mLastGnssPositionInformation.elevation(),
                                                                mLastGnssPositionInformation.speed(),
                                                                mLastGnssPositionInformation.direction(),
                                                                mSatellitesInfo, 0, 0, 0,
                                                                mLastGnssPositionInformation.hacc(),
                                                                mLastGnssPositionInformation.vacc(),
                                                                mLastGnssPositionInformation.utcDateTime(),
                                                                QChar(), 0, -1, static_cast<int>( mSatellitesID.size() ), QChar( 'A' ), mSatellitesID, mSatelliteInformationValid,
                                                                mLastGnssPositionInformation.verticalSpeed(),
                                                                mLastGnssPositionInformation.magneticVariation(),
                                                                0, mGeoPositionSource->sourceName() );
      emit lastGnssPositionInformationChanged( mLastGnssPositionInformation );
    }
  }
}

void QfInternalGnssReceiver::handleSatellitesInViewUpdated( const QList<QGeoSatelliteInfo> &satellites )
{
  if ( satellites.isEmpty() )
    return;

  mSatellitesInfo.clear();
  for ( const QGeoSatelliteInfo &satellite : satellites )
  {
    QgsSatelliteInfo satelliteInfo;
    satelliteInfo.elevation = satellite.hasAttribute( QGeoSatelliteInfo::Elevation )
                                ? satellite.attribute( QGeoSatelliteInfo::Elevation )
                                : std::numeric_limits<double>::quiet_NaN();
    satelliteInfo.azimuth = satellite.hasAttribute( QGeoSatelliteInfo::Azimuth )
                              ? satellite.attribute( QGeoSatelliteInfo::Azimuth )
                              : std::numeric_limits<double>::quiet_NaN();
    satelliteInfo.id = satellite.satelliteIdentifier();
    satelliteInfo.signal = satellite.signalStrength();
    satelliteInfo.inUse = mSatellitesID.contains( satellite.satelliteIdentifier() );
    mSatellitesInfo << satelliteInfo;
  }
}

void QfInternalGnssReceiver::handleError( QGeoPositionInfoSource::Error positioningError )
{
  switch ( positioningError )
  {
    case QGeoPositionInfoSource::AccessError:
    case QGeoPositionInfoSource::ClosedError:
    {
      qDebug() << positioningError;
      break;
    }

    case QGeoPositionInfoSource::UnknownSourceError:
    case QGeoPositionInfoSource::UpdateTimeoutError:
    case QGeoPositionInfoSource::NoError:
    {
      break;
    }
  }

  return;
}

void QfInternalGnssReceiver::handleSatelliteError( QGeoSatelliteInfoSource::Error satelliteError )
{
  switch ( satelliteError )
  {
    case QGeoSatelliteInfoSource::AccessError:
    {
      qDebug() << satelliteError;
      break;
    }

    case QGeoSatelliteInfoSource::ClosedError:
    {
      qDebug() << satelliteError;
      mSatelliteInformationValid = false;
      mSatellitesID.clear();
      mSatellitesInfo.clear();
    }

    case QGeoSatelliteInfoSource::UnknownSourceError:
    case QGeoSatelliteInfoSource::UpdateTimeoutError:
    case QGeoSatelliteInfoSource::NoError:
    {
      break;
    }
  }

  return;
}
