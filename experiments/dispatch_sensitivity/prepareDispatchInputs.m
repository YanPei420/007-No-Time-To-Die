function data = prepareDispatchInputs(source)
%PREPAREDISPATCHINPUTS Build the same three-source input as main in a temporary folder.
tmp = tempname;
mkdir(tmp);
cleanup = onCleanup(@() rmdir(tmp,'s')); %#ok<NASGU>
copyfile(fullfile(source,'1b-incentive.csv'),tmp);
unzip(fullfile(source,'demanddata_2025.csv.zip'),tmp);
unzip(fullfile(source,'embedded_archive_2025_dayahead.zip'),tmp);
file = fullfile(tmp,'gb_data.csv');
prepareNESO(tmp,file);
data = loadData(file);
end
