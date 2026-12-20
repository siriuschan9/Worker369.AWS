function Rename-Ebs
{
    [Alias('ebs_rn')]
    [CmdletBinding(DefaultParameterSetName = 'VolumeName', SupportsShouldProcess)]
    param (
        [Parameter(ParameterSetName = 'VolumeId', Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [string]
        $VolumeId,

        [Parameter(ParameterSetName = 'VolumeName', Mandatory, Position = 0)]
        [string]
        $VolumeName,

        [Parameter(Mandatory, Position = 1)]
        [string]
        $NewName
    )

    BEGIN
    {
        # For easy pick up.
        $_param_set = $PSCmdlet.ParameterSetName
    }

    PROCESS
    {
        # Use snake_case.
        $_volume_id   = $VolumeId
        $_volume_name = $VolumeName
        $_new_name    = $NewName

        # Configure the filter to query the EBS Volume.
        $_filter_name  = $_param_set -eq 'VolumeId' ? 'volume-id' : 'tag:Name'
        $_filter_value = $_param_set -eq 'VolumeId' ? $_volume_id : $_volume_name

        $_filter = [Amazon.EC2.Model.Filter]@{
            Name   = $_filter_name
            Values = $_filter_value
        }

        # Query the list of EBS Volumes to rename first.
        try {
            $_ebs_list = Get-EC2Volume -Verbose:$false -Filter $_filter
        }
        catch {
            # Remove caught exception emitted into $Error list.
            Pop-ErrorRecord $_

            # Report error as non-terminating.
            $PSCmdlet.WriteError($_)

            # Exit early.
            return
        }

        # If no EBS Volumes matched the filter value, exit early.
        if (-not $_ebs_list)
        {
            Write-Error "No EBS Volumes were found for '$_filter_value'."
            return
        }

        # Loop through each EBS Volume to perform the renaming.
        $_ebs_list | ForEach-Object {

            # Generate a friendly display string for the EBS Volume.
            $_format_ebs = $_ | Get-ResourceString `
                -IdPropertyName 'VolumeId' -TagPropertyName 'Tags' -StringFormat IdAndName -PlainText

            if ($PSCmdlet.ShouldProcess($_format_ebs, 'Rename EBS Volume'))
            {
                try {
                    New-EC2Tag -Verbose:$false -Tag @{Key = 'Name'; Value = $_new_name} $_.VolumeId
                }
                catch {
                    # Remove caught exception emitted into $Error list.
                    Pop-ErrorRecord $_

                    # Report error as non-terminating.
                    $PSCmdlet.WriteError($_)
                }
            }
        }
    }
}